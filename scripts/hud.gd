class_name Hud
extends Control
## All screen-space UI, drawn in code, in three canvas layers so that only what
## changes gets re-recorded:
##   this node  - the players' 3D views (static draw commands; the textures update by themselves)
##   _slow      - bars, timeline, minimap frame, prompts, cards: redrawn at SLOW_HZ
##   _fast      - things that move with the camera or animate every frame: objective
##                marker, watch meter, banners, lock-picking, flashes

# the UI canvas: 1152 x 648 at 16:9, wider on ultrawide, taller on 16:10 / 4:3 (aspect
# "expand"); set by the game each frame (Gfx.ui_size). Lay out from the edges / centre.
static var W := 1152.0
static var H := 648.0
const LEVEL_RECT := Rect2(0, 56, 1152, 544)
const SLOW_HZ := 20.0

var game  # game.gd
var title_sel := 0
var confetti: Array = []
var ci: CanvasItem = self    # the layer currently being drawn
var _slow: Control
var _fast: Control
var _slow_t := 0.0
var _view_sig := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 2:
		var c := Control.new()
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		if i == 0:
			_slow = c
			c.draw.connect(func(): _layer(c, _draw_slow))
		else:
			_fast = c
			c.draw.connect(func(): _layer(c, _draw_fast))


func _layer(c: CanvasItem, fn: Callable) -> void:
	ci = c
	if game != null and game.level != null:
		fn.call(Gfx.now())
	ci = self


func _process(delta: float) -> void:
	if game == null or game.level == null:
		return
	# views: re-record only when which viewport is shown (or where) changes
	var sig := ""
	for v in game.views:
		if v.active:
			sig += "%d%s" % [v.index, v.rect]
	if sig != _view_sig:
		_view_sig = sig
		queue_redraw()
	var st: String = game.state_name()
	var animating: bool = Gfx.now() - game.fx_card_at < 0.4 or st == "TITLE" or st == "LOBBY" or settings_open() \
		or game.get("pause_open") == true
	# settings hook: HUD size shrinks the heist overlays towards the centre (menus stay full size)
	var k: float = GameSettings.inst().hud_scale() if st == "PLAYING" and game.get("pause_open") != true else 1.0
	if _slow.scale.x != k or _slow.pivot_offset != Vector2(W, H) / 2.0:
		for c: Control in [_slow, _fast]:
			c.pivot_offset = Vector2(W, H) / 2.0
			c.scale = Vector2(k, k)
	_slow_t -= delta
	if _slow_t <= 0.0 or animating:
		_slow_t = 1.0 / SLOW_HZ
		_slow.queue_redraw()
	_fast.queue_redraw()


func settings_open() -> bool:
	return game != null and game.get("settings_open") == true


func _draw() -> void:
	if game == null or game.level == null:
		return
	for v in game.views:
		if v.active:
			draw_texture_rect(v.vp.get_texture(), v.rect, false)
	if game.split_active():
		draw_rect(Rect2(W / 2.0 - 1.5, 0, 3, H), Color(0.02, 0.02, 0.04))


func _draw_slow(t: float) -> void:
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
				_draw_view_overlay_slow(v, t)
	_draw_top_bar(t)
	_draw_timeline(t)
	if st != "BRIEFING" and game.get("tablet_up") != true:
		_draw_feed(t)     # (hidden under the planning tablet)
	if st == "PLAYING":
		_draw_vote(t)
	match st:
		"BRIEFING":
			_draw_briefing(t)
		"FAILED":
			_draw_failed(t)
		"WON":
			_draw_won(t)
		"OUT_OF_TURNS":
			_draw_card(t, "OUT OF LOOPS", Gfx.DANGER, "The heist took too many loops.\nUndo a loop and try a tighter plan.",
				[["BACKSPACE", "undo last loop"], ["R", "restart heist"], ["ESC", "menu"]])


func _draw_fast(t: float) -> void:
	var st: String = game.state_name()
	if st == "PLAYING":
		for v in game.views:
			if v.active and v.actor:
				_draw_view_overlay_fast(v, t)
		_draw_police(t)
		_draw_go_banner(t)
		if game.lockpick != null:
			_draw_lockpick(t, game.lockpick)
		if game.get("keypad_open") == true:
			_draw_keypad(t)
		if game.get("tablet_up") == true:
			_draw_tablet(t)
		if game.ping_wheel:
			_draw_ping_wheel(t)
	elif st == "REWIND":
		_draw_rewind(t)
	var since: float = t - game.fx_spotted_at
	if since < 0.5:
		ci.draw_rect(Rect2(-W, -H, W * 3, H * 3), Color(Gfx.DANGER, (0.08 if Gfx.calm_fx else 0.25) * (1.0 - since / 0.5)))
	if st != "TITLE" and st != "LOBBY":
		_draw_pause(t)
	_draw_confirm(t)
	if game.dealing != "":
		# the host is proving a fresh job (the solver plays it on a worker thread)
		var r := Rect2(W / 2.0 - 230, H / 2.0 - 34, 460, 68)
		Gfx.rrect(ci, r, Color(Gfx.PANEL, 0.95), 6, Color(Gfx.GOLD, 0.6), 1)
		Gfx.text_c(ci, Gfx.bold(), r.get_center() + Vector2(0, -6), game.dealing, 14, Gfx.GOLD)
		var dots := ".".repeat(1 + int(t * 3.0) % 3)
		Gfx.text_c(ci, Gfx.font(), r.get_center() + Vector2(0, 16), "checking the plans hold up" + dots, 11, Gfx.TEXT_DIM)


# ---------------------------------------------------------------- pause menu & confirm

func _draw_pause(t: float) -> void:
	if game.get("pause_open") != true or settings_open():
		return
	ci.draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.5))
	var items: Array = game.pause_items()
	var r := Rect2(W / 2.0 - 170, H / 2.0 - 40 - items.size() * 20, 340, 92 + items.size() * 40)
	Gfx.rrect(ci, r, Color(0.035, 0.038, 0.045, 0.97), 8, Color(1, 1, 1, 0.1), 1)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Gfx.GOLD)
	ci.draw_string(Gfx.heading(), r.position + Vector2(24, 38), "PAUSED", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Gfx.TEXT)
	var sub := "the loop keeps running online" if game.net.active and game.state_name() == "PLAYING" else ""
	if sub != "":
		ci.draw_string(Gfx.font(), Vector2(r.end.x - 24 - Gfx.text_w(Gfx.font(), sub, 11), r.position.y + 36), sub,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Gfx.GOLD, 0.8))
	for i in items.size():
		var it: Array = items[i]
		var y: float = r.position.y + 74 + i * 40
		var sel: bool = i == game.pause_sel
		var row := Rect2(r.position.x + 12, y - 20, r.size.x - 24, 34)
		if sel:
			ci.draw_rect(row, Color(1, 1, 1, 0.07))
			ci.draw_rect(Rect2(row.position, Vector2(2, row.size.y)), Gfx.GOLD)
		var col: Color = (Gfx.TEXT if sel else Gfx.TEXT_DIM) if it[2] else Color(Gfx.TEXT_DIM, 0.45)
		ci.draw_string(Gfx.bold(), Vector2(row.position.x + 16, y + 3), it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
		if it[3] != "":
			ci.draw_string(Gfx.font(), Vector2(row.end.x - 14 - Gfx.text_w(Gfx.font(), it[3], 11), y + 2), it[3],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Gfx.TEXT_DIM, 0.8))
	_draw_keys(Vector2(r.position.x, r.end.y - 18), [["W / S", "select"], ["ENTER", "choose"], ["ESC", "resume"]], r.size.x)


func _draw_confirm(t: float) -> void:
	var cf = game.get("confirm")
	if cf == null or cf.is_empty():
		return
	ci.draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.45))
	var body: String = cf["body"]
	var r := Rect2(W / 2.0 - 220, H / 2.0 - 90, 440, 180)
	Gfx.rrect(ci, r, Color(0.035, 0.038, 0.045, 0.98), 8, Color(1, 1, 1, 0.1), 1)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Gfx.DANGER)
	Gfx.text_c(ci, Gfx.heading(), Vector2(r.get_center().x, r.position.y + 42), cf["title"], 19, Gfx.TEXT)
	ci.draw_multiline_string(Gfx.font(), r.position + Vector2(30, 76), body, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 60, 13,
		-1, Gfx.TEXT_DIM)
	_draw_keys(Vector2(r.position.x, r.end.y - 22), [["ENTER", cf["yes"]], ["ESC", "cancel"]], r.size.x)


# ---------------------------------------------------------------- top bar

func _level_title() -> String:
	var parts := String(game.level.def["name"]).split(". ")
	return parts[1] if parts.size() > 1 else String(game.level.def["name"])


func _draw_top_bar(t: float) -> void:
	# a thin translucent strip: title left, loops + crew centre, haul + clock right
	ci.draw_rect(Rect2(0, 0, W, 40), Color(0, 0, 0, 0.38))
	ci.draw_rect(Rect2(0, 40, W, 1), Color(1, 1, 1, 0.06))
	ci.draw_string(Gfx.font(), Vector2(20, 17), game.job_label(game.level_index), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	ci.draw_string(Gfx.heading(), Vector2(20, 33), _level_title().to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Gfx.TEXT)

	var max_loops: int = game.max_loops()
	var par: int = game.par()
	var x0 := 340.0 + (W - Gfx.DESIGN.x) / 2.0
	ci.draw_string(Gfx.font(), Vector2(x0, 25), "LOOP", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	x0 += 38
	for i in max_loops:
		var r := Rect2(x0 + i * 18, 17, 14, 6)
		var n := i + 1
		if n < game.loop_no:
			ci.draw_rect(r, Color(Gfx.GHOST_TINT, 0.75))
		elif n == game.loop_no:
			ci.draw_rect(r, Gfx.GOLD)
		else:
			ci.draw_rect(r, Color(1, 1, 1, 0.12))
		if n == par:
			ci.draw_rect(Rect2(r.end.x + 1.5, 13, 1, 14), Color(Gfx.GOLD, 0.5))
	ci.draw_string(Gfx.font(), Vector2(x0 + max_loops * 18 + 4, 25), "par %d" % par, HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
		Color(Gfx.GOLD, 0.7))

	var cx := x0 + max_loops * 18 + 56
	ci.draw_string(Gfx.font(), Vector2(cx, 25), "CREW", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	cx += 42
	cx = _draw_crew_row(Vector2(cx, 20))
	for g in game.ghosts:
		Gfx.player_shape(ci, g.player, Vector2(cx, 20), 4.5, Color(g.color.lerp(Gfx.GHOST_TINT, 0.4), 0.9), 1.5)
		cx += 14

	ci.draw_string(Gfx.font(), Vector2(W - 240, 25), "HAUL", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	ci.draw_string(Gfx.heading(), Vector2(W - 206, 27), "$%d" % haul(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Gfx.GOLD)

	var remaining: int = maxi(game.loop_ticks - game.tick, 0)
	var urgent: bool = remaining < 300 and game.state_name() == "PLAYING"
	Gfx.text_c(ci, Gfx.heading(), Vector2(W - 56, 20), game.fmt_time(remaining + 59), 22, Gfx.DANGER if urgent else Gfx.TEXT)

	var frac := 1.0 - float(game.tick) / maxf(game.loop_ticks, 1)
	ci.draw_rect(Rect2(0, 40, W * frac, 2), Gfx.DANGER if urgent else Color(Gfx.GOLD, 0.8))


## Live crew chips (up to 4): shape + colour, a tick when done, red when cuffed,
## hollow when disconnected. Returns the x after the row.
func _draw_crew_row(p: Vector2) -> float:
	var playing: bool = game.state_name() == "PLAYING"
	for i in game.lives.size():
		var a: Actor = game.lives[i]
		var is_gone: bool = i < game.gone.size() and game.gone[i]
		if is_gone:
			Gfx.player_shape(ci, a.player, p, 5.5, Color(a.color, 0.5), 1.5)
		else:
			Gfx.player_shape(ci, a.player, p, 5.5, a.color)
		if a.cuffed:
			ci.draw_arc(p, 8.0, 0, TAU, 16, Gfx.DANGER, 1.5)
		if playing and i < game.done.size() and game.done[i]:
			ci.draw_polyline(PackedVector2Array([p + Vector2(-3, 10), p + Vector2(-1, 12), p + Vector2(3, 8)]), Gfx.GOOD, 1.5)
		p.x += 18
	return p.x


## "End loop" vote during a loop: how many live players pressed Enter.
func _draw_vote(t: float) -> void:
	if not _vote_shown():
		return
	var voters: Array = game.voters()
	var me: int = game.players.find(Gfx.SEATS[game.net.local_idx])
	var mine: bool = me >= 0 and me < game.done.size() and game.done[me]
	var txt := "DONE %d/%d" % [game.votes_done(), voters.size()]
	txt += "  ·  ENTER " + ("not done" if mine else "I'm done")
	# bottom-right corner above the timeline (the centre is where your mittens hold things)
	var pw := Gfx.text_w(Gfx.bold(), txt, 11) + 16.0
	var at := Vector2(W - 16.0 - pw / 2.0, H - 59.0)
	var bar := _controls_bar(Rect2(0, 0, W, H))
	if bar.size.x > 0.0 and at.x - pw / 2.0 < bar.end.x + 6.0:
		at.y = bar.position.y - 16.0
	Gfx.pill(ci, at, txt, 11, Color(0.03, 0.03, 0.04, 0.78), Gfx.GOOD if mine else Gfx.TEXT, 8)
	if game.net.active and Time.get_ticks_msec() - game.net.last_bundle_ms > 1000:
		var who: Array = game.net.waiting_for()
		var msg := "Waiting for %s..." % ", ".join(who) if not who.is_empty() else "Waiting for the host..."
		Gfx.pill(ci, Vector2(W / 2.0, 140), msg, 13, Color(0, 0, 0, 0.6), Gfx.GOLD, 9)


func _vote_shown() -> bool:
	var voters: Array = game.voters()
	return not (voters.is_empty() or game.lives.size() < 2 and game.votes_done() == 0)


## First-loop controls hint opacity (fades out after ~12 s).
func _hints_k() -> float:
	var show := 1.0 if game.loop_no == 1 else 0.0
	return show * clampf((14.0 * 60.0 - game.tick) / 120.0, 0.0, 1.0)


## The bottom HUD never overlaps: timeline (616..636) at the bottom; above it the
## carried-item chip (bottom-left), the first-loop controls bar (centre, 576..600) and the
## "DONE" vote pill (bottom-right; it moves above the controls bar if they would touch).


## Bonus valuables carried out + coins (the main loot is added when you escape).
func haul() -> int:
	return game.level.haul + game.level.coins_taken * 10


# ---------------------------------------------------------------- timeline

func _draw_timeline(t: float) -> void:
	var r := Rect2(W / 2.0 - 480, H - 32, 960, 20)
	var bar := Rect2(r.position.x + 64, r.position.y + 5, r.size.x - 64, 10)
	ci.draw_string(Gfx.font(), r.position + Vector2(0, 14), "TIMELINE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	ci.draw_rect(bar, Color(0, 0, 0, 0.35))
	var loop: float = maxf(game.loop_ticks, 1)
	for s in range(0, int(loop / 60.0) + 1, 5):
		var x := bar.position.x + bar.size.x * (s * 60.0 / loop)
		ci.draw_rect(Rect2(x, bar.end.y, 1, 3), Color(1, 1, 1, 0.2))
	var rows: int = maxi(game.recordings.size(), 1)
	var row_h := bar.size.y / rows
	for i in game.recordings.size():
		var rec: Dictionary = game.recordings[i]
		var c: Color = Gfx.PLAYER[rec["player"]]
		var y: float = bar.position.y + row_h * i
		var path: PackedVector2Array = rec["path"]
		var end_x := bar.size.x * (path.size() / loop)
		ci.draw_rect(Rect2(bar.position.x, y + 1, end_x, maxf(row_h - 2.0, 1.0)), Color(c, 0.22))
		for m in rec["marks"]:
			var x := bar.position.x + bar.size.x * (float(m["tick"]) / loop)
			var passed: bool = game.state_name() == "PLAYING" and m["tick"] < game.tick
			ci.draw_rect(Rect2(x - 1, y, 2, row_h), Color(c, 0.4 if passed else 1.0))
	for i in game.cur.size():
		for m in game.cur[i]["marks"]:
			var x := bar.position.x + bar.size.x * (float(m["tick"]) / loop)
			ci.draw_rect(Rect2(x - 1, bar.position.y - 2, 2, bar.size.y + 4), Color(game.lives[i].color, 0.9))
	var px: float = bar.position.x + bar.size.x * (game.tick / loop)
	ci.draw_rect(Rect2(px - 1, bar.position.y - 3, 2, bar.size.y + 6), Color.WHITE)


# ---------------------------------------------------------------- feed & minimap

func _draw_feed(t: float) -> void:
	var y := 58.0
	var f := Gfx.font()
	for e in game.feed:
		var age: float = t - e["time"]
		if age > 5.0:
			continue
		var a := clampf(5.0 - age, 0.0, 1.0) * clampf(age * 6.0, 0.0, 1.0)
		var s: String = e["text"]
		var w := Gfx.text_w(f, s, 12) + 22
		var r := Rect2(16, y, w, 22)
		ci.draw_rect(r, Color(0, 0, 0, 0.5 * a))
		ci.draw_rect(Rect2(r.position, Vector2(2, r.size.y)), Color(e["color"], a))
		ci.draw_string(f, r.position + Vector2(11, 15), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT, a))
		y += 25


## Hold-Tab planning tablet: the crew's scouted map (fog of war kept across loops),
## everyone's markers, pings and echo paths, and where the job stands. You walk at half
## speed while it's up. Render only: the sim just sees the TABLET input bit.
func _draw_tablet(t: float) -> void:
	if game.minimap_vp == null:
		return
	var tex: Texture2D = game.minimap_vp.get_texture()
	var ts := Vector2(game.minimap_vp.size)
	var area := Rect2(70, 70, W - 140, H - 130)
	var k := minf(area.size.x / ts.x, (area.size.y - 60) / ts.y)
	var mr := Rect2(area.get_center() - ts * k / 2.0 + Vector2(0, 14), ts * k)
	var frame := mr.grow(18)
	frame.position.y -= 34
	frame.size.y += 34 + 22
	ci.draw_rect(Rect2(0, 0, W, H), Color(0.0, 0.0, 0.02, 0.45))
	Gfx.rrect(ci, frame.grow(6), Color(0.08, 0.085, 0.1, 0.98), 16)
	Gfx.rrect(ci, frame, Color(0.02, 0.025, 0.035, 0.98), 10, Color(1, 1, 1, 0.07), 1)
	ci.draw_texture_rect(tex, mr, false)
	Gfx.text_c(ci, Gfx.bold(), Vector2(frame.position.x + 70, frame.position.y + 22), "TABLET", 13, Color(Gfx.TEXT, 0.9))
	ci.draw_string(Gfx.font(), Vector2(frame.position.x + 120, frame.position.y + 27),
		"%s   ·   scouted map (kept between loops)" % _level_title(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Gfx.TEXT, 0.55))
	var lr := frame.position + Vector2(frame.size.x - 16, 26)
	var objs: Dictionary = game.objective(game.local_view())
	if not objs.is_empty():
		var s := "NEXT: %s" % objs["label"]
		var w := Gfx.text_w(Gfx.bold(), s, 12)
		ci.draw_string(Gfx.bold(), lr - Vector2(w, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, objs["col"])
	if objs.has("p2"):     # only once the crew has seen it (never a ring in unscouted black)
		var op: Vector2 = mr.position + Vector2(objs["p2"]) * (mr.size.x / (game.level.w * Level.TILE))
		var pulse := 0.5 + 0.5 * sin(t * 5.0)
		ci.draw_arc(op, 9 + pulse * 5, 0, TAU, 28, Color(objs["col"], 0.9 - pulse * 0.5), 2.0)
	# viewing cones for the crew (same colours / shapes as their markers)
	var kk: float = mr.size.x / (game.level.w * Level.TILE)
	for v in game.views:
		if v.actor == null:
			continue
		var p: Vector2 = mr.position + v.actor.position * kk
		var a: float = v.yaw
		var pts := PackedVector2Array([p, p + Vector2.from_angle(a - 0.45) * 26, p + Vector2.from_angle(a + 0.45) * 26])
		ci.draw_colored_polygon(pts, Color(v.actor.color, 0.3))
	# legend
	var y := frame.end.y - 14
	var x := frame.position.x + 16
	for e in [["?", Color(0.3, 0.32, 0.4), "unscouted"], ["o", Gfx.GOLD, "your echoes' marks"], ["!", Gfx.DANGER, "ping (%s, hold: wheel)" % GameSettings.inst().hint("p1_ping")]]:
		ci.draw_circle(Vector2(x + 5, y - 4), 5, e[1])
		ci.draw_string(Gfx.font(), Vector2(x + 14, y), e[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(Gfx.TEXT, 0.6))
		x += Gfx.text_w(Gfx.font(), e[2], 10) + 34
	if game.fog != null and game.fog.intel != 0:     # bought intel (progression): what this tablet adds
		var names: Array = []
		for pair in [[Fog.I_BLUEPRINT, "layout"], [Fog.I_GUARDS, "guard routes"], [Fog.I_CAMS, "cameras"], [Fog.I_TIP, "tip"]]:
			if game.fog.intel & pair[0]:
				names.append(pair[1])
		var s := "INTEL  ·  " + "  ·  ".join(names)
		var pw := Gfx.text_w(Gfx.bold(), s, 10) + 18
		Gfx.pill(ci, Vector2(x + pw / 2.0, y - 4), s, 10, Color(Gfx.GOLD, 0.16), Gfx.GOLD, 9)
	var hint := "release TAB to put it away"
	ci.draw_string(Gfx.font(), Vector2(frame.end.x - 16 - Gfx.text_w(Gfx.font(), hint, 10), y), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(Gfx.TEXT, 0.45))


## A slim compass across the top of the view: headings, plus a diamond toward the objective.
const COMPASS_HALF := 150.0


func _draw_compass(v: PlayerView) -> void:
	if game.get("tablet_up") == true:
		return
	var r: Rect2 = v.rect
	var cx := r.get_center().x
	var y := r.position.y + (100.0 if game.net.active else 74.0)
	var half := COMPASS_HALF
	var span := PI * 0.75          # what the strip shows either side of straight ahead
	Gfx.rrect(ci, Rect2(cx - half - 8, y - 11, half * 2 + 16, 22), Color(0, 0, 0, 0.32), 11)
	# 2D map: x east, y south; yaw 0 = east
	for d in [[-PI / 2, "N"], [0.0, "E"], [PI / 2, "S"], [PI, "W"], [-PI / 4, "NE"], [PI / 4, "SE"], [3 * PI / 4, "SW"], [-3 * PI / 4, "NW"]]:
		var rel := wrapf(float(d[0]) - v.yaw, -PI, PI)
		if absf(rel) > span:
			continue
		var x := cx + rel / span * half
		var a := 1.0 - absf(rel) / span
		var main: bool = String(d[1]).length() == 1
		Gfx.text_c(ci, Gfx.bold() if main else Gfx.font(), Vector2(x, y + 4), d[1], 11 if main else 9, Color(1, 1, 1, a * (0.85 if main else 0.5)))
	for i in 24:
		var rel := wrapf(i * TAU / 24.0 - v.yaw, -PI, PI)
		if absf(rel) > span or i % 3 == 0:
			continue
		var x := cx + rel / span * half
		ci.draw_line(Vector2(x, y - 7), Vector2(x, y - 3), Color(1, 1, 1, 0.25 * (1.0 - absf(rel) / span)), 1.0)
	ci.draw_line(Vector2(cx, y - 11), Vector2(cx, y - 6), Color(1, 1, 1, 0.8), 2.0)
	var obj: Dictionary = game.objective(v)
	if obj.has("p2") and v.actor != null:
		var to: Vector2 = Vector2(obj["p2"]) - v.actor.position
		var rel := wrapf(to.angle() - v.yaw, -PI, PI)
		var x := cx + clampf(rel / span, -1.0, 1.0) * half
		var col: Color = obj["col"]
		var p := Vector2(x, y + 15)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), col)


## The use prompt: only when you're close to something and looking at it. Neutral by
## default ("E" and a small icon); the Guided labels setting spells the action out.
func _draw_prompt(v: PlayerView, c: Vector2) -> void:
	var a: Actor = v.actor
	if game.state_name() != "PLAYING" or a == null or game.get("tablet_up") == true or game.get("keypad_open") == true:
		return
	var info: Dictionary = game.level.interact_info(a)
	if info.is_empty():
		return
	if info.has("cell") and game.fog != null and game.fog.hidden(info["cell"]):
		return            # a hidden latch / passage you haven't found: no prompt gives it away
	var to: Vector2 = Vector2(info["pos"]) - a.position
	if to.length() > 14.0 and absf(wrapf(to.angle() - v.yaw, -PI, PI)) > deg_to_rad(40.0):
		return
	var guided: bool = game.get("guided_labels") == true
	var hold: bool = info.get("hold", false)
	# a device that needs more hands at once and isn't moving: "1 / 2" and a crew glyph
	var need: Vector2i = game.level.coop_need(a, game.ghosts + game.lives)
	if need != Vector2i.ZERO:
		var txt := "%d / %d" % [need.x, need.y]
		var nw := Gfx.text_w(Gfx.bold(), txt, 13) + 40
		var nr := Rect2(c.x - nw / 2.0, c.y + (68 if guided else 66), nw, 24)
		var pulse := 0.6 + 0.4 * absf(sin(Gfx.now() * 4.0))
		Gfx.rrect(ci, nr, Color(0, 0, 0, 0.55), 12, Color(Gfx.GOLD, 0.5 * pulse), 1)
		var col := Color(Gfx.GOLD, pulse)
		ci.draw_circle(nr.position + Vector2(13, 9), 3.2, col)          # a little person: head
		ci.draw_arc(nr.position + Vector2(13, 19), 6.0, PI, TAU, 10, col, 2.0)   # shoulders
		Gfx.text_c(ci, Gfx.bold(), nr.position + Vector2(nw / 2.0 + 10, 12), txt, 13, col)
	var key := GameSettings.inst().hint("p1_use") + (" hold" if hold else "")
	if guided:
		var prompt: String = info["verb"]
		var f := Gfx.font()
		var w := Gfx.text_w(f, prompt, 14) + 48 + (30 if hold else 0)
		var pr := Rect2(c.x - w / 2.0, c.y + 34, w, 28)
		Gfx.rrect(ci, pr, Color(0, 0, 0, 0.55), 4)
		Gfx.key_hint(ci, pr.position + Vector2(8, 19), key, prompt, 14)
		_draw_hold_progress(a, pr)
		return
	var pr := Rect2(c.x - 34 - (14 if hold else 0), c.y + 30, 68 + (28 if hold else 0), 30)
	Gfx.rrect(ci, pr, Color(0, 0, 0, 0.45), 15)
	var x := pr.position.x + 9
	x += Gfx.key_hint(ci, Vector2(x, pr.position.y + 20), key, "", 13)
	_icon(String(info.get("icon", "hand")), Vector2(pr.end.x - 18, pr.get_center().y), Gfx.TEXT)
	_draw_hold_progress(a, pr)


## A device that takes a steady hold (tape hack, card lift): a filling bar under the prompt.
func _draw_hold_progress(a: Actor, pr: Rect2) -> void:
	if game.level.dev == null:
		return
	var k: float = game.level.dev.hold_progress(a)
	if k < 0.0:
		return
	var bar := Rect2(pr.position.x + 6, pr.end.y + 5, pr.size.x - 12, 5)
	Gfx.rrect(ci, bar, Color(0, 0, 0, 0.5), 2.5)
	Gfx.rrect(ci, Rect2(bar.position, Vector2(bar.size.x * clampf(k, 0.0, 1.0), bar.size.y)), Gfx.GOOD, 2.5)


## Little line icons for the prompt (no words).
func _icon(kind: String, p: Vector2, col: Color) -> void:
	match kind:
		"key":
			ci.draw_arc(p + Vector2(-4, 0), 4, 0, TAU, 14, col, 1.6)
			ci.draw_line(p + Vector2(0, 0), p + Vector2(8, 0), col, 1.6)
			ci.draw_line(p + Vector2(6, 0), p + Vector2(6, 3), col, 1.6)
		"keypad":
			for i in 9:
				ci.draw_circle(p + Vector2(-5 + (i % 3) * 5, -5 + (i / 3) * 5), 1.3, col)
		"hold":
			ci.draw_arc(p, 6, -PI / 2, PI, 18, col, 1.6)
			ci.draw_circle(p, 2.0, col)
		"talk":   # two speech bubbles
			Gfx.rrect(ci, Rect2(p + Vector2(-8, -7), Vector2(11, 8)), col, 3)
			Gfx.rrect(ci, Rect2(p + Vector2(-1, -1), Vector2(10, 8)), Color(col, 0.6), 3)
		"climb":
			ci.draw_polyline(PackedVector2Array([p + Vector2(-6, 3), p + Vector2(0, -4), p + Vector2(6, 3)]), col, 1.8)
			ci.draw_line(p + Vector2(0, -4), p + Vector2(0, 7), col, 1.6)
		"give":
			ci.draw_line(p + Vector2(-7, 0), p + Vector2(6, 0), col, 1.6)
			ci.draw_polyline(PackedVector2Array([p + Vector2(2, -4), p + Vector2(7, 0), p + Vector2(2, 4)]), col, 1.6)
		"drop":
			ci.draw_line(p + Vector2(0, -7), p + Vector2(0, 5), col, 1.6)
			ci.draw_polyline(PackedVector2Array([p + Vector2(-4, 1), p + Vector2(0, 6), p + Vector2(4, 1)]), col, 1.6)
		"card":   # a keycard with a chip
			Gfx.rrect(ci, Rect2(p + Vector2(-8, -5), Vector2(16, 10)), Color(0, 0, 0, 0), 2, col, 1.4)
			ci.draw_rect(Rect2(p + Vector2(-5, -2), Vector2(4, 3)), col)
			ci.draw_line(p + Vector2(1, 2), p + Vector2(6, 2), col, 1.2)
		"palm":   # an open hand
			ci.draw_arc(p + Vector2(0, 3), 4.5, 0, TAU, 14, col, 1.6)
			for i in 4:
				ci.draw_line(p + Vector2(-4.5 + i * 3, 0), p + Vector2(-5.5 + i * 3.6, -7 + absf(i - 1.5) * 1.2), col, 1.5)
			ci.draw_line(p + Vector2(4, 3), p + Vector2(8, 0), col, 1.5)
		"relay":  # two buttons joined by an arrow
			ci.draw_circle(p + Vector2(-5, 0), 2.6, col)
			ci.draw_arc(p + Vector2(5, 0), 2.6, 0, TAU, 12, col, 1.4)
			ci.draw_line(p + Vector2(-2, 0), p + Vector2(2, 0), col, 1.2)
		"fuse":   # a toggle switch
			Gfx.rrect(ci, Rect2(p + Vector2(-4, -7), Vector2(8, 14)), Color(0, 0, 0, 0), 2, col, 1.4)
			ci.draw_line(p + Vector2(0, 1), p + Vector2(3, -5), col, 2.0)
		"radio":  # a boombox
			Gfx.rrect(ci, Rect2(p + Vector2(-8, -4), Vector2(16, 10)), Color(0, 0, 0, 0), 2, col, 1.4)
			ci.draw_arc(p + Vector2(-4, 1), 2.2, 0, TAU, 10, col, 1.2)
			ci.draw_arc(p + Vector2(4, 1), 2.2, 0, TAU, 10, col, 1.2)
			ci.draw_line(p + Vector2(-5, -4), p + Vector2(-2, -8), col, 1.2)
		"mirror": # a slanted pane with a bent ray
			ci.draw_line(p + Vector2(-6, 6), p + Vector2(6, -6), col, 2.2)
			ci.draw_polyline(PackedVector2Array([p + Vector2(-8, 0), p + Vector2(0, 0), p + Vector2(0, -8)]), Color(col, 0.6), 1.2)
		"tape":   # two reels
			ci.draw_arc(p + Vector2(-4, 0), 3.4, 0, TAU, 12, col, 1.5)
			ci.draw_arc(p + Vector2(4, 0), 3.4, 0, TAU, 12, col, 1.5)
			ci.draw_line(p + Vector2(-4, 3.4), p + Vector2(4, 3.4), col, 1.2)
		"gear", "safe":
			ci.draw_arc(p, 5, 0, TAU, 16, col, 1.6)
			for i in 6:
				ci.draw_line(p + Vector2.from_angle(i * TAU / 6) * 5, p + Vector2.from_angle(i * TAU / 6) * 7.5, col, 1.6)
		_:
			ci.draw_circle(p, 3.0, col)
			ci.draw_arc(p, 6.5, 0, TAU, 16, Color(col, 0.6), 1.2)


## Ping wheel (hold Q / Y): three wedges round the screen centre, picked with the mouse or
## the right stick; letting go sends the highlighted kind, the centre cancels.
func _draw_ping_wheel(_t: float) -> void:
	var c := Vector2(W / 2, H / 2)
	var pick: int = game.ping_choice()
	ci.draw_circle(c, 112, Color(0, 0, 0, 0.45))
	ci.draw_arc(c, 22, 0, TAU, 24, Color(Gfx.TEXT, 0.5), 1.5)
	# [kind, angle of the wedge centre, colour, word, glyph]
	for w in [[Actor.PING_GO, -PI / 2, Gfx.GOOD, "GO HERE", "v"], [Actor.PING_DANGER, -PI / 6 + PI / 3, Gfx.DANGER, "DANGER", "!"],
			[Actor.PING_WAIT, PI + PI / 6 - PI / 3, Gfx.GOLD, "WAIT", "II"]]:
		var on: bool = pick == w[0]
		var col: Color = w[2]
		var a0: float = w[1] - PI / 3 + 0.06
		var pts := PackedVector2Array()
		for i in 13:
			pts.append(c + Vector2.from_angle(a0 + (2 * PI / 3 - 0.12) * i / 12.0) * 104)
		for i in 13:
			pts.append(c + Vector2.from_angle(a0 + (2 * PI / 3 - 0.12) * (12 - i) / 12.0) * 30)
		ci.draw_colored_polygon(pts, Color(col, 0.75 if on else 0.28))
		var lp: Vector2 = c + Vector2.from_angle(w[1]) * 68
		ci.draw_circle(lp + Vector2(0, -8), 12, Color(col, 1.0) if on else Color(0.1, 0.1, 0.12, 0.8))
		Gfx.text_c(ci, Gfx.bold(), lp + Vector2(0, -7), w[4], 14, Color.WHITE)
		Gfx.text_c(ci, Gfx.bold(), lp + Vector2(0, 16), w[3], 12, Color.WHITE if on else Color(Gfx.TEXT, 0.8))
	if game.ping_aim.length() > 4.0:
		ci.draw_line(c, c + game.ping_aim.limit_length(100), Color(1, 1, 1, 0.6), 2.0)
	Gfx.text_c(ci, Gfx.font(), c + Vector2(0, 130), "let go to ping  ·  centre cancels", 11, Color(Gfx.TEXT, 0.7))


## Keypad overlay: what you've typed (as dots) on a little 3x4 pad. Digits go to the sim as
## input bits; the code itself is on the monitor / sticky note, never on this screen.
func _draw_keypad(t: float) -> void:
	var kp: Dictionary = game._keypad_near()
	var r := Rect2(W / 2.0 - 110, H / 2.0 - 150, 220, 300)
	Gfx.rrect(ci, r.grow(4), Color(0.05, 0.05, 0.06, 0.95), 14)
	Gfx.rrect(ci, r, Color(0.14, 0.15, 0.18), 10, Color(1, 1, 1, 0.08), 1)
	var scr := Rect2(r.position + Vector2(18, 18), Vector2(r.size.x - 36, 44))
	Gfx.rrect(ci, scr, Color(0.04, 0.09, 0.07), 6)
	var n := int(kp.get("len", 4))
	var typed: String = game.keypad_typed
	var col := Color(0.6, 1.0, 0.8)
	if kp.get("solved", false):
		Gfx.text_c(ci, Gfx.bold(), scr.get_center() + Vector2(0, 7), "OPEN", 20, Gfx.GOOD)
	else:
		for i in n:
			var p := scr.get_center() + Vector2((i - (n - 1) / 2.0) * 30, 0)
			if i < typed.length():
				ci.draw_circle(p, 6, col)
			else:
				ci.draw_line(p + Vector2(-8, 8), p + Vector2(8, 8), Color(col, 0.5), 2.0)
	var strikes := int(kp.get("strikes", 0))
	for i in int(kp.get("max_strikes", 2)):
		ci.draw_circle(Vector2(r.end.x - 26 - i * 14, r.position.y + 74), 4, Gfx.DANGER if i < strikes else Color(0.3, 0.3, 0.32))
	var labels := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", ""]
	for i in 12:
		if labels[i] == "":
			continue
		var b := Rect2(r.position + Vector2(30 + (i % 3) * 56, 92 + (i / 3) * 44), Vector2(48, 36))
		var last: bool = typed.length() > 0 and labels[i] == typed[typed.length() - 1]
		Gfx.rrect(ci, b, Color(0.85, 0.86, 0.9) if not last else Color(1, 1, 1), 6)
		Gfx.text_c(ci, Gfx.bold(), b.get_center() + Vector2(0, 7), labels[i], 18, Color(0.1, 0.1, 0.12))
	Gfx.text_c(ci, Gfx.font(), Vector2(r.get_center().x, r.end.y + 22), "0-9 type   BACKSPACE clear   E / ESC close", 11, Color(Gfx.TEXT, 0.75))


# ---------------------------------------------------------------- per-player overlay

## Parts of a player's overlay that only change with the game state (redrawn at SLOW_HZ).
func _draw_view_overlay_slow(v: PlayerView, t: float) -> void:
	var r: Rect2 = v.rect
	var c := r.get_center()
	var a: Actor = v.actor
	if game.net.active:
		Gfx.pill(ci, Vector2(r.position.x + 82, 72), "PLAYER %s" % a.player, 12, Color(a.color, 0.85), Color(0.04, 0.04, 0.05), 8)
	if a.cuffed:
		var cr := Rect2(c.x - 250, c.y - 118, 500, 58)
		Gfx.rrect(ci, cr, Color(0.06, 0.02, 0.03, 0.82), 4, Color(Gfx.DANGER, 0.7), 1)
		Gfx.text_c(ci, Gfx.bold(), cr.get_center() + Vector2(0, -10), "CUFFED", 22, Gfx.DANGER)
		Gfx.text_c(ci, Gfx.font(), cr.get_center() + Vector2(0, 14),
			"A crewmate (or an echo) must press %s next to you.   %s  I'm done" % [GameSettings.inst().hint("p1_use"),
				GameSettings.inst().hint("p1_done")], 12, Gfx.TEXT)
	_draw_prompt(v, c)
	# controls: only during the first loop, fading out after ~12 s
	var show := _hints_k()
	var bar := _controls_bar(r)
	if show > 0.0:
		Gfx.rrect(ci, bar, Color(0.03, 0.03, 0.04, 0.75 * show), 5, Color(1, 1, 1, 0.06 * show), 1)
		var x := bar.position.x + 10
		for k in control_keys():
			x += Gfx.key_hint(ci, Vector2(x, r.end.y - 56), k[0], k[1], 11, show)
	if a.held != null:
		_draw_carry_chip(v, a, bar)


## The first-loop controls bar: follows the bindings (Settings > Controls) and the device in use.
func control_keys() -> Array:
	var gs := GameSettings.inst()
	return [[gs.move_hint(), "move"], [gs.hint("p1_sprint"), "sprint"], [gs.hint("p1_use"), "use (hold)"],
		[gs.hint("p1_throw"), "throw / shove"], [gs.hint("p1_ping"), "ping (hold: wheel)"], [gs.hint("p1_tablet"), "tablet"],
		[gs.hint("p1_done"), "I'm done"], [gs.hint("p1_camera"), "camera"]]


## The first-loop controls bar above the timeline (empty once it has faded out).
func _controls_bar(r: Rect2) -> Rect2:
	if _hints_k() <= 0.0:
		return Rect2()
	var total := 0.0
	for k in control_keys():
		total += maxf(Gfx.text_w(Gfx.bold(), k[0], 11) + 10.0, 20.0) + 14.0 + Gfx.text_w(Gfx.font(), k[1], 11)
	return Rect2(r.get_center().x - total / 2.0 - 10, r.end.y - 72, total + 12, 24)


## What you're holding: a small chip in the bottom-left corner above the timeline, so it
## never covers the item in your mittens (or the controls bar).
func _draw_carry_chip(v: PlayerView, a: Actor, avoid: Rect2) -> void:
	var r: Rect2 = v.rect
	var kind: String = a.held["kind"]
	var wt: float = Level.ITEMS.get(kind, {}).get("weight", 1.0)
	var col: Color = Gfx.GOLD if wt > 0.7 else Color(1.0, 0.62, 0.3)
	var label := Level.item_name(kind).to_upper()
	var sub := "F throw"
	if wt < 0.99:
		sub = "%d%% slower  ·  F throw" % roundi((1.0 - wt) * 100.0)
	var w := maxf(Gfx.text_w(Gfx.bold(), label, 12), Gfx.text_w(Gfx.font(), sub, 10)) + 34.0
	var chip := Rect2(r.position.x + 16, minf(r.end.y - 8.0, H - 40.0) - 38.0, w, 38)
	if avoid.size.x > 0.0 and chip.intersects(avoid.grow(4)):
		chip.position.y = avoid.position.y - 6.0 - chip.size.y
	Gfx.rrect(ci, chip, Color(0.03, 0.03, 0.04, 0.78), 6, Color(1, 1, 1, 0.07), 1)
	ci.draw_rect(Rect2(chip.position + Vector2(0, 7), Vector2(3, chip.size.y - 14)), col)
	ci.draw_circle(chip.position + Vector2(16, 15), 3.5, col)
	ci.draw_string(Gfx.bold(), chip.position + Vector2(25, 19), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	ci.draw_string(Gfx.font(), chip.position + Vector2(25, 32), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)


## Parts that move with the camera or pulse (redrawn every frame).
func _draw_view_overlay_fast(v: PlayerView, t: float) -> void:
	var c := v.rect.get_center()
	var a: Actor = v.actor
	_draw_objective(v, t)
	_draw_compass(v)
	_draw_police_eta(v, t)
	# someone is watching you: a thin ring fills around the crosshair
	var watch := 0.0
	for d in game.level.guards + game.level.cams:
		if d.get("watching") == a:
			watch = maxf(watch, d.get("sus", 0.0))
	if watch > 0.0:
		var col := Gfx.GOLD.lerp(Gfx.DANGER, watch)
		ci.draw_arc(c, 26, 0, TAU, 48, Color(0, 0, 0, 0.35), 4.0)
		ci.draw_arc(c, 26, -PI / 2, -PI / 2 + TAU * watch, 48, col, 3.0)
		Gfx.text_c(ci, Gfx.bold(), c + Vector2(0, -44), "DETECTED" if watch > 0.8 else "BEING WATCHED", 11, col)
	# crosshair: a small dot
	ci.draw_circle(c, 2.6, Color(0, 0, 0, 0.45))
	ci.draw_circle(c, 2.0, Color(1, 1, 1, 0.9))


## A marker floating over the objective (loot, then exit), clamped to the screen edge.
func _draw_objective(v: PlayerView, t: float) -> void:
	var obj: Dictionary = game.objective(v)
	if obj.is_empty():
		return
	if not obj.has("pos"):
		# nobody has seen the loot yet: a goal, but no direction (scouting matters)
		if game.get("tablet_up") == true:
			return
		var y := v.rect.position.y + (100.0 if game.net.active else 74.0) + 34.0
		var a := 0.65 + 0.25 * sin(t * 2.4)
		Gfx.text_c(ci, Gfx.bold(), Vector2(v.rect.get_center().x + 1, y + 1), obj["label"], 12, Color(0, 0, 0, 0.6))
		Gfx.text_c(ci, Gfx.bold(), Vector2(v.rect.get_center().x, y), obj["label"], 12, Color(obj["col"], a))
		return
	var s: Vector3 = v.to_screen(obj["pos"])
	var r: Rect2 = v.rect.grow(-40)
	r.position.y += 50
	r.size.y -= 140
	var p := Vector2(s.x, s.y)
	var off := false
	if s.z < 0.0:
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
	var pts := PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 0), p + Vector2(0, 8), p + Vector2(-7, 0), p + Vector2(0, -8)])
	ci.draw_polyline(pts, Color(0, 0, 0, 0.5), 3.5)
	ci.draw_polyline(pts, col, 1.5)
	ci.draw_circle(p, 2.0, col)
	var label := "%s  %dm" % [obj["label"], int(dist)]
	Gfx.text_c(ci, Gfx.bold(), p + Vector2(1, 21), label, 11, Color(0, 0, 0, 0.6))
	Gfx.text_c(ci, Gfx.bold(), p + Vector2(0, 20), label, 11, col)
	if off:
		var dir := (p - v.rect.get_center()).normalized()
		var tip := p + dir * 16
		ci.draw_colored_polygon(PackedVector2Array([tip, tip - dir * 7 + dir.orthogonal() * 4, tip - dir * 7 - dir.orthogonal() * 4]), col)


# ---------------------------------------------------------------- police & lock-picking

func _draw_police(t: float) -> void:
	var left: int = game.level.police_ticks
	if left <= 0:
		return
	var red := fmod(t, 0.8) < 0.4 or Gfx.calm_fx     # reduce flashing: steady red
	var col := Color(0.95, 0.25, 0.25) if red else Color(0.3, 0.45, 1.0)
	for i in 4:
		var a := 0.08 * (1.0 - i / 4.0)
		ci.draw_rect(Rect2(0, 42 + i * 6, W, 6), Color(col, a))
		ci.draw_rect(Rect2(0, H - 6 - i * 6, W, 6), Color(col, a))
	# the arrival time sits beside each player's compass (see _draw_police_eta)


## Police ETA as a chip docked to the right end of the compass bar (never over it).
func _draw_police_eta(v: PlayerView, t: float) -> void:
	var left: int = game.level.police_ticks
	if left <= 0:
		return
	var red := fmod(t, 0.8) < 0.4 or Gfx.calm_fx
	var col := Color(0.95, 0.25, 0.25) if red else Color(0.3, 0.45, 1.0)
	var y := v.rect.position.y + (100.0 if game.net.active else 74.0)
	var r := Rect2(v.rect.get_center().x + COMPASS_HALF + 16, y - 13, 112, 26)
	Gfx.rrect(ci, r, Color(0.03, 0.03, 0.04, 0.8), 13, Color(col, 0.8), 1)
	ci.draw_circle(r.position + Vector2(14, 13), 4.0, col)
	ci.draw_string(Gfx.font(), r.position + Vector2(24, 17), "POLICE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Gfx.TEXT_DIM)
	ci.draw_string(Gfx.heading(), r.position + Vector2(64, 19), game.fmt_time(left + 59), HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
		Gfx.TEXT)


func _draw_lockpick(t: float, lp: Lockpick) -> void:
	var c := Vector2(W / 2.0, H / 2.0 + 10)
	var shake := Vector2(sin(t * 80.0), 0) * lp.shake * 6.0
	var r := Rect2(c.x - 220, c.y - 120, 440, 240)
	ci.draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.3))
	var o := r.position + shake
	Gfx.rrect(ci, Rect2(o, r.size), Color(0.035, 0.038, 0.045, 0.94), 6, Color(1, 1, 1, 0.1), 1)
	ci.draw_rect(Rect2(o, Vector2(r.size.x, 2)), Gfx.GOLD)
	Gfx.text_c(ci, Gfx.heading(), o + Vector2(220, 28), "CRACK THE SAFE", 18, Gfx.TEXT)
	for i in Lockpick.PINS:
		var px := o.x + 220 - (Lockpick.PINS - 1) * 28.0 + i * 56.0
		var set_pin := i < lp.pin
		var base := Rect2(px - 12, o.y + 52, 24, 48)
		ci.draw_rect(base, Color(1, 1, 1, 0.05))
		var ph := 16.0 if set_pin else 32.0
		ci.draw_rect(Rect2(px - 7, o.y + 52 + (48 - ph) - (12 if set_pin else 0), 14, ph), Gfx.GOOD if set_pin else
			(Gfx.GOLD if i == lp.pin else Color(0.45, 0.47, 0.52)))
	var tr := Rect2(o.x + 40, o.y + 128, 360, 22)
	ci.draw_rect(tr, Color(0, 0, 0, 0.5))
	ci.draw_rect(tr, Color(1, 1, 1, 0.08), false, 1.0)
	var zr := Rect2(tr.position.x + tr.size.x * (lp.zone - lp.width / 2.0), tr.position.y, tr.size.x * lp.width, tr.size.y)
	if not lp.blind:
		ci.draw_rect(zr, Color(Gfx.GOLD, 0.45 + 0.45 * lp.flash))
	elif lp.flash > 0.0:
		ci.draw_rect(zr, Color(Gfx.GOLD, 0.6 * lp.flash))
	var nx := tr.position.x + tr.size.x * lp.needle
	var ncol := Color.WHITE
	if lp.blind and lp.in_zone():
		ncol = Gfx.GOLD   # blind: the pick only "feels" the sweet spot
		ci.draw_rect(Rect2(nx - 8, tr.position.y, 16, tr.size.y), Color(Gfx.GOLD, 0.3))
	ci.draw_rect(Rect2(nx - 1.5, tr.position.y - 6, 3, tr.size.y + 12), ncol)
	var me: Actor = game.local_view().actor
	var sp: Actor = game.level.spotter_for(me) if me != null else null
	var srow := Vector2(o.x + 220, o.y + 172)
	if sp != null:
		Gfx.text_c(ci, Gfx.bold(), srow, "SPOTTER %s AT THE TERMINAL  ·  sweet spot shown" % sp.tag, 12, Gfx.GOOD)
	else:
		Gfx.text_c(ci, Gfx.bold(), srow, "CRACKING BLIND  ·  the pick glows in the sweet spot", 12, Gfx.DANGER)
	if lp.done:
		Gfx.text_c(ci, Gfx.heading(), o + Vector2(220, 205), "OPEN", 18, Gfx.GOOD)
	else:
		var gs := GameSettings.inst()
		var pick := gs.hint("p1_use") if gs.using_pad else gs.hint("p1_use") + " / click"
		Gfx.text_c(ci, Gfx.font(), o + Vector2(220, 200), "%s in the sweet spot   ·   a miss drops a pin   ·   %s give up" % [
			pick, gs.menu_glyph("ESC")], 12, Gfx.TEXT_DIM)


func _draw_lobby(t: float) -> void:
	ci.draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.022, 0.03, 0.75))
	var r := Rect2(W / 2.0 - 280, H / 2.0 - 154, 560, 300)
	Gfx.rrect(ci, r, Gfx.PANEL, 6, Gfx.PANEL_EDGE, 1)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Gfx.GOLD)
	var cx := r.get_center().x
	if game.typing_ip:
		Gfx.text_c(ci, Gfx.heading(), Vector2(cx, r.position.y + 46), "JOIN A FRIEND", 24, Gfx.TEXT)
		Gfx.text_c(ci, Gfx.font(), Vector2(cx, r.position.y + 84), "Host IP address", 13, Gfx.TEXT_DIM)
		var box := Rect2(cx - 170, r.position.y + 102, 340, 42)
		Gfx.rrect(ci, box, Color(0, 0, 0, 0.45), 4, Color(1, 1, 1, 0.2), 1)
		var caret := "|" if fmod(t, 1.0) < 0.5 else " "
		Gfx.text_c(ci, Gfx.bold(), box.get_center(), game.join_ip + caret, 20, Gfx.TEXT)
		if game.lobby_msg != "":
			ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 30, r.position.y + 178), game.lobby_msg,
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 60, 13, -1, Gfx.DANGER)
		if GameSettings.inst().using_pad:
			_draw_keys(Vector2(r.position.x, r.end.y - 26), [["D-PAD ↑↓", "digit"], ["D-PAD →", "add"],
				["BACKSPACE", "delete"], ["ENTER", "connect"], ["ESC", "back"]], r.size.x)
		else:
			_draw_keys(Vector2(r.position.x, r.end.y - 26), [["ENTER", "connect"], ["ESC", "back"]], r.size.x)
		return
	if not game.net.active:
		Gfx.text_c(ci, Gfx.heading(), Vector2(cx, r.position.y + 46), "JOINING", 24, Gfx.TEXT)
		var dots := ".".repeat(int(t * 2.0) % 4)
		ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 30, r.position.y + 110), game.lobby_msg + dots,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 60, 15, -1, Gfx.TEXT)
		_draw_keys(Vector2(r.position.x, r.end.y - 26), [["ESC", "cancel"]], r.size.x)
		return
	_draw_lobby_seats(r)


## The crew lobby: 4 seats (shape, colour, name, ready, ping), the host's IP and the heist.
func _draw_lobby_seats(r: Rect2) -> void:
	var net: Net = game.net
	var cx := r.get_center().x
	Gfx.text_c(ci, Gfx.heading(), Vector2(cx, r.position.y + 34), "CREW LOBBY", 22, Gfx.TEXT)
	Gfx.text_c(ci, Gfx.font(), Vector2(cx, r.position.y + 58), "Host IP: " + game.host_ip_text() if net.is_host
		else "Seat %s  ·  waiting for the host to pick a job" % Gfx.SEATS[net.local_idx], 12, Gfx.TEXT_DIM)
	for s in Net.MAX_SEATS:
		var p: String = Gfx.SEATS[s]
		var row := Rect2(r.position.x + 40, r.position.y + 76 + s * 34, r.size.x - 80, 28)
		var taken: bool = net.seat_peer[s] != 0
		Gfx.rrect(ci, row, Color(1, 1, 1, 0.06 if taken else 0.025), 4,
			Color(Gfx.PLAYER[p], 0.7) if s == net.local_idx else Color(0, 0, 0, 0), 1)
		Gfx.player_shape(ci, p, row.position + Vector2(18, 14), 7, Gfx.PLAYER[p] if taken else Color(Gfx.PLAYER[p], 0.3))
		ci.draw_string(Gfx.bold(), row.position + Vector2(36, 19), p, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.PLAYER[p])
		if not taken:
			ci.draw_string(Gfx.font(), row.position + Vector2(60, 19), "open seat", HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
				Gfx.TEXT_DIM)
			continue
		var nm: String = net.seat_name[s] + ("  (you)" if s == net.local_idx else "") + ("  · host" if s == 0 else "")
		ci.draw_string(Gfx.font(), row.position + Vector2(60, 19), nm, HORIZONTAL_ALIGNMENT_LEFT, 260, 13, Gfx.TEXT)
		if s > 0:
			ci.draw_string(Gfx.font(), row.position + Vector2(row.size.x - 170, 19), "%d ms" % net.seat_ping[s],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
		var rd: bool = net.seat_ready[s]
		Gfx.pill(ci, Vector2(row.end.x - 48, row.get_center().y), "READY" if rd else "NOT READY", 10,
			Color(Gfx.GOOD, 0.25) if rd else Color(1, 1, 1, 0.08), Gfx.GOOD if rd else Gfx.TEXT_DIM, 7)
	var hy := r.position.y + 226
	if net.is_host:
		Gfx.text_c(ci, Gfx.bold(), Vector2(cx, hy), "<  %s  >" % _choice_text(game.choice_job(title_sel)), 13, Gfx.GOLD)
	if game.lobby_msg != "":
		Gfx.text_c(ci, Gfx.font(), Vector2(cx, hy + 20), game.lobby_msg, 12, Gfx.DANGER)
	var keys: Array = [["A / D", "difficulty"], ["ENTER", "start"], ["ESC", "close lobby"]] if net.is_host \
		else [["ENTER", "ready"], ["ESC", "leave"]]
	_draw_keys(Vector2(r.position.x, r.end.y - 14), keys, r.size.x)


# ---------------------------------------------------------------- banners & cards

func _draw_go_banner(t: float) -> void:
	var since: float = t - game.fx_turn_start
	if since > 1.2:
		return
	var a := clampf(1.2 - since, 0.0, 1.0)
	var frozen: bool = game.freeze_ticks > 0
	var c := Vector2(W / 2.0, H / 2.0 - 40)
	var txt := "LOOP %d" % game.loop_no if frozen else "GO"
	ci.draw_rect(Rect2(c.x - 160, c.y - 34, 320, 1), Color(1, 1, 1, 0.35 * a))
	ci.draw_rect(Rect2(c.x - 160, c.y + 34, 320, 1), Color(1, 1, 1, 0.35 * a))
	Gfx.text_c(ci, Gfx.heading(), c, txt, 40, Color(Gfx.TEXT, a))
	if frozen:
		var sub := "%d live  +  %d echo%s" % [game.lives.size(), game.ghosts.size(), "" if game.ghosts.size() == 1 else "es"]
		Gfx.text_c(ci, Gfx.font(), c + Vector2(0, 52), sub, 13, Color(Gfx.TEXT_DIM, a))


func _draw_rewind(t: float) -> void:
	var k: float = game.rewind_progress()
	ci.draw_rect(Rect2(0, 0, W, H), Color(0.15, 0.35, 0.6, 0.12))
	for i in 10:
		var y := fmod(i * 67.0 + t * 260.0, H)
		ci.draw_rect(Rect2(0, y, W, 1), Color(0.6, 0.85, 1, 0.08))
	var c := Vector2(W / 2.0, H / 2.0)
	Gfx.text_c(ci, Gfx.heading(), c, "REWIND", 40, Color.WHITE)
	Gfx.text_c(ci, Gfx.font(), c + Vector2(0, 38), "your runs become echoes that join the crew", 13, Color(1, 1, 1, 0.7))
	ci.draw_rect(Rect2(c.x - 140, c.y + 60, 280, 2), Color(1, 1, 1, 0.15))
	ci.draw_rect(Rect2(c.x - 140, c.y + 60, 280 * k, 2), Color.WHITE)


func _card_rect(t: float, height: float) -> Rect2:
	var since: float = t - game.fx_card_at
	var e := 1.0 - pow(1.0 - clampf(since * 4.0, 0.0, 1.0), 3.0)
	return Rect2(W / 2.0 - 300, H * 0.66 - height / 2.0 + (1.0 - e) * 16.0, 600, height)


func _card_frame(t: float, r: Rect2, accent: Color) -> float:
	var since: float = t - game.fx_card_at
	var a := clampf(since * 4.0, 0.0, 1.0)
	ci.draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.3 * a))
	Gfx.rrect(ci, r, Color(Gfx.PANEL, 0.94 * a), 6, Color(1, 1, 1, 0.08 * a), 1)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(accent, a))
	return a


func _draw_keys(left: Vector2, keys: Array, width: float) -> void:
	var total := 0.0
	var f := Gfx.font()
	for k in keys:
		total += maxf(Gfx.text_w(Gfx.bold(), k[0], 12) + 10, 20) + 14 + Gfx.text_w(f, k[1], 12) + 18
	var x := left.x + (width - total) / 2.0
	for k in keys:
		x += Gfx.key_hint(ci, Vector2(x, left.y), k[0], k[1], 12) + 18


func _draw_card(t: float, title: String, accent: Color, body: String, keys: Array) -> void:
	var r := _card_rect(t, 200)
	_card_frame(t, r, accent)
	Gfx.text_c(ci, Gfx.heading(), Vector2(r.get_center().x, r.position.y + 42), title, 28, accent)
	ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 40, r.position.y + 84), body, HORIZONTAL_ALIGNMENT_CENTER,
		r.size.x - 80, 14, -1, Gfx.TEXT)
	_draw_keys(Vector2(r.position.x, r.end.y - 24), keys, r.size.x)


func _draw_briefing(t: float) -> void:
	var lv: Dictionary = game.level.def
	var since: float = t - game.fx_card_at
	var e := 1.0 - pow(1.0 - clampf(since * 4.0, 0.0, 1.0), 3.0)
	var r := Rect2(24 - (1.0 - e) * 30.0, 60, 390, 540)
	Gfx.rrect(ci, r, Color(Gfx.PANEL, 0.92 * e), 6, Color(1, 1, 1, 0.08 * e), 1)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(Gfx.GOLD, e))
	var x := r.position.x + 26
	var y := r.position.y + 36
	var mode := "SOLO" if game.is_solo() else "CREW OF %d" % game.players.size()
	if game.net.active:
		mode = "ONLINE  ·  YOU ARE %s" % Gfx.SEATS[game.net.local_idx]
	ci.draw_string(Gfx.font(), Vector2(x, y), "%s   ·   LOOP %d OF %d   ·   %s" % [game.job_label(game.level_index), game.loop_no,
		game.max_loops(), mode], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
	var best: int = game.best_stars(game.level_index)
	for i in 3:
		ci.draw_rect(Rect2(r.end.x - 66 + i * 14, y - 9, 10, 10), Gfx.GOLD if i < best else Color(1, 1, 1, 0.12))
	y += 40
	ci.draw_string(Gfx.heading(), Vector2(x, y), _level_title().to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Gfx.TEXT)
	y += 24
	ci.draw_rect(Rect2(x, y - 8, 3, 14), Gfx.GOOD)
	ci.draw_string(Gfx.bold(), Vector2(x + 10, y + 4), String(lv["goal"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 70, 12, Gfx.GOOD)
	y += 32
	ci.draw_multiline_string(Gfx.font(), Vector2(x, y), lv["hint"], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 52, 13, -1, Gfx.TEXT_DIM)
	y += 176
	ci.draw_rect(Rect2(x, y, r.size.x - 52, 1), Color(1, 1, 1, 0.08))
	y += 26
	ci.draw_string(Gfx.font(), Vector2(x, y), "THIS LOOP'S CREW", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
	y += 24
	var cx := x
	for a in game.lives:
		var you: bool = game.net.active and a.player == Gfx.SEATS[game.net.local_idx]
		var name: String = ("YOU (%s)" % a.player) if you else (a.player if game.is_solo() else "PLAYER " + a.player)
		if game.lives.size() > 2:
			name = ("YOU" if you else a.player)
		Gfx.player_shape(ci, a.player, Vector2(cx + 5, y - 4), 5, a.color)
		ci.draw_string(Gfx.bold(), Vector2(cx + 15, y + 1), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
		cx += Gfx.text_w(Gfx.bold(), name, 12) + 30
	for g in game.ghosts:
		var gc: Color = g.color.lerp(Gfx.GHOST_TINT, 0.4)
		if cx > r.end.x - 60:
			cx = x
			y += 20
		Gfx.player_shape(ci, g.player, Vector2(cx + 5, y - 4), 4.5, gc, 1.5)
		ci.draw_string(Gfx.bold(), Vector2(cx + 15, y + 1), g.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, gc)
		cx += Gfx.text_w(Gfx.bold(), g.tag, 12) + 30
	y += 26
	var expl := "Everyone plays at the same time. When the loop ends, the level rewinds and each of you leaves an echo that repeats your moves exactly." \
		if game.ghosts.is_empty() else "Echoes replay their last run exactly (routes on the map). They can't react, so plan around them."
	if game.is_solo() and game.ghosts.is_empty():
		expl = "Play a loop. When it ends, the level rewinds and your echo repeats everything you did, so next loop you have help."
	if game.players.size() != game.level.crew_size:
		expl = "The crew changed since this heist started (planned for %d). Press %s to restart it for %d players." % [
			game.level.crew_size, GameSettings.inst().menu_glyph("R"), game.players.size()]
	ci.draw_multiline_string(Gfx.font(), Vector2(x, y), expl, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 52, 12, -1, Gfx.TEXT_DIM)
	var ky := r.end.y - 52
	var gh = game.prog.gear_hud if game.prog != null else null
	if gh != null and gh.can_edit():
		var trim: bool = game.level.gear.echo_id() == "echo_trim"
		var cap := ("click to edit echoes (%s)" if GameSettings.inst().using_pad else "edit echoes (%s)") % ("Echo Trim" if trim else "Delay Line")
		ci.draw_rect(Rect2(x - 8, ky - 40, r.size.x - 36, 27), Color(Gfx.GHOST_TINT, 0.10))
		Gfx.key_hint(ci, Vector2(x, ky - 24), "T", cap, 12)
	Gfx.key_hint(ci, Vector2(x, ky), "ENTER", "start loop", 12)
	if game.loop_no > 1:     # nothing to undo before the first loop
		Gfx.key_hint(ci, Vector2(x + 180, ky), "BACKSPACE", "undo loop", 12)
	Gfx.key_hint(ci, Vector2(x, ky + 28), "[ ]", "change heist", 12)
	Gfx.key_hint(ci, Vector2(x + 180, ky + 28), "O", "settings", 12)


func _draw_failed(t: float) -> void:
	if t - game.fx_spotted_at < 0.55:
		return
	var a: Actor = game.spotted_actor
	if a == null and game.spotted_by == "police":
		_draw_card(t, "BUSTED", Gfx.DANGER, "The police arrived at %s.\nOnce you take something valuable, you have %d seconds to get the loot out." % [
			game.fmt_time(game.tick), roundi(game.level.police_seconds())],
			_retry_keys())
		return
	var paradox: bool = a != null and a.is_ghost
	var who: String = a.tag if a else "?"
	var body := ""
	if paradox:
		body = "Echo %s was spotted by %s at %s.\nEchoes can't dodge: someone changed what it was counting on." % [who, game.spotted_by, game.fmt_time(game.tick)]
	else:
		body = "Player %s was caught by %s at %s.\nStay out of the light, or move while it looks away." % [a.player if a else "?", game.spotted_by, game.fmt_time(game.tick)]
	_draw_card(t, "PARADOX" if paradox else "SPOTTED", Gfx.DANGER, body,
		_retry_keys())


## The retry card's keys: undo only when there is a previous loop to undo.
func _retry_keys() -> Array:
	if game.loop_no > 1:
		return [["ENTER", "retry loop"], ["BACKSPACE", "undo previous loop"], ["ESC", "menu"]]
	return [["ENTER", "retry loop"], ["ESC", "menu"]]


func _draw_won(t: float) -> void:
	var r := _card_rect(t, 250)
	_card_frame(t, r, Gfx.GOLD)
	var cx := r.get_center().x
	Gfx.text_c(ci, Gfx.font(), Vector2(cx, r.position.y + 30), "HEIST COMPLETE", 12, Gfx.TEXT_DIM)
	# the same figure as the payout receipt (net, after the fence), not just the bag's face value
	var pay: Dictionary = game.prog.last_payout if game.prog != null else {}
	var amt: int = int(pay.get("p", {}).get("net", 1000 + haul())) if pay.get("result", "") == "won" else 1000 + haul()
	Gfx.text_c(ci, Gfx.heading(), Vector2(cx, r.position.y + 70), Progression.money(amt), 40, Gfx.GOLD)
	var stars: int = game.last_stars
	var since: float = t - game.fx_card_at
	for i in 3:
		var appear := clampf((since - 0.25 - i * 0.15) * 5.0, 0.0, 1.0)
		var rr := Rect2(cx - 40 + i * 30 - 9, r.position.y + 112, 18, 18)
		ci.draw_rect(rr, Color(1, 1, 1, 0.08))
		if i < stars:
			ci.draw_rect(rr.grow(-9.0 * (1.0 - appear)), Gfx.GOLD)
	Gfx.text_c(ci, Gfx.font(), Vector2(cx, r.position.y + 162),
		"Escaped in loop %d  (par %d)" % [game.loop_no, game.par()], 14, Gfx.TEXT)
	var keys: Array = [["R", "replay heist"], ["ESC", "menu"]]
	keys.push_front(["ENTER", "next job" if LevelGen.is_dealt(game.next_job()) else "next heist"])
	_draw_keys(Vector2(r.position.x, r.end.y - 24), keys, r.size.x)


# ---------------------------------------------------------------- title & settings

## Lobby line for a choice: "PRO  ·  sealed dossier" / "TRAINING  ·  HEIST 1: THE NAME".
func _choice_text(job: int) -> String:
	if LevelGen.is_dealt(job):
		var T: Dictionary = LevelGen.tier_info(LevelGen.tier_of(job))
		var lock := "" if game.prog.tier_unlocked(LevelGen.tier_of(job)) else "  ·  CREW RANK %d" % T["rank"]
		return "%s  ·  %s%s" % [T["name"], T["tag"].to_upper(), lock]
	return "TRAINING  ·  %s" % String(game.levels[job]["name"]).to_upper()


## A title-screen card: a difficulty (the job itself stays sealed until the briefing), or
## the next training heist on the first run.
func _job_card(r: Rect2, job: int, sel: bool) -> void:
	var dealt := LevelGen.is_dealt(job)
	var T: Dictionary = LevelGen.tier_info(LevelGen.tier_of(job)) if dealt else {}
	var locked: bool = dealt and not game.prog.tier_unlocked(LevelGen.tier_of(job))
	var accent: Color = LevelGen.tier_color(LevelGen.tier_of(job)) if dealt else Gfx.GOOD
	Gfx.rrect(ci, r, Color(0.05, 0.055, 0.065, 0.9) if not sel else Color(0.08, 0.085, 0.1, 0.95), 6,
		Color(1, 1, 1, 0.08) if not sel else Color(accent, 0.8), 1)
	if sel:
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), accent)
	var cw := r.size.x
	var head := ("DIFFICULTY  ·  " + String(T["tag"]).to_upper()) if dealt else "TRAINING  ·  HEIST %d" % (job + 1)
	ci.draw_string(Gfx.font(), r.position + Vector2(18, 30), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
	var title := String(T["name"]) if dealt else String(String(game.levels[job]["name"]).split(". ")[-1]).to_upper()
	var fs := 19
	while fs > 11 and Gfx.text_w(Gfx.heading(), title, fs) > cw - 36:
		fs -= 1     # long names shrink to fit the card instead of being cut
	ci.draw_string(Gfx.heading(), r.position + Vector2(18, 62), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		(accent if dealt else Gfx.TEXT) if sel else Color(Gfx.TEXT, 0.75))
	if locked:
		ci.draw_string(Gfx.font(), r.position + Vector2(18, 92), "Opens at Crew Rank %d" % T["rank"], HORIZONTAL_ALIGNMENT_LEFT,
			cw - 30, 11, Color(Gfx.TEXT_DIM, 0.9))
		return
	var best: int = game.best_stars(job)
	for s in 3:
		ci.draw_rect(Rect2(r.position.x + 18 + s * 14, r.position.y + 86, 10, 10), Gfx.GOLD if s < best else Color(1, 1, 1, 0.1))
	if dealt:
		ci.draw_string(Gfx.font(), r.position + Vector2(68, 96), "×%.1f payout  ·  crew %s" % [T["mult"], T["crew_hint"]],
			HORIZONTAL_ALIGNMENT_LEFT, cw - 80, 10, Color(Gfx.TEXT_DIM, 0.9))


func _draw_title(t: float) -> void:
	ci.draw_rect(Rect2(0, 0, W, H), Color(0.015, 0.017, 0.022, 0.55))
	ci.draw_set_transform(Vector2(0, (H - Gfx.DESIGN.y) / 2.0).floor())    # taller screens: centred
	var c := Vector2(W / 2.0, 118)
	# a single faint echo offset behind the wordmark
	Gfx.text_c(ci, Gfx.heading(), c + Vector2(-10, 0), "ECHO LOOP", 78, Color(Gfx.GHOST_TINT, 0.12))
	Gfx.text_c(ci, Gfx.heading(), c, "ECHO LOOP", 78, Gfx.TEXT)
	Gfx.text_c(ci, Gfx.font(), c + Vector2(0, 54), "A co-op heist where every loop, your past selves join the crew", 15, Gfx.TEXT_DIM)

	var choices: Array = game.job_choices()
	var n: int = choices.size()
	var gap := 16.0
	var cw := minf(240.0, (W - 80.0 - gap * (n - 1)) / n)
	var x0 := W / 2.0 - (n * cw + (n - 1) * gap) / 2.0
	for i in n:
		var job: int = choices[i]
		var sel := i == posmod(title_sel, n)
		var r := Rect2(x0 + i * (cw + gap), 228, cw, 116)
		_job_card(r, job, sel)

	var items := [["SOLO", "Team up with your own echoes"], ["HIDEOUT", "Contracts, intel, crew perks and your wardrobe"],
		["HOST ONLINE", "Start a game and invite a friend"],
		["JOIN ONLINE", "Join a friend's game by IP"], ["SETTINGS", "Graphics, audio, controls and accessibility"],
		["STORY", "Replay the intro: how the crew began"], ["QUIT", "Close the game"]]
	var y := 378.0
	var panel := Rect2(W / 2.0 - 246, y - 28, 492, items.size() * 28 + 20)
	Gfx.rrect(ci, panel, Color(0.03, 0.032, 0.04, 0.86), 8, Color(1, 1, 1, 0.07), 1)
	for i in items.size():
		var sel: bool = i == game.menu_sel
		var row := Rect2(W / 2.0 - 230, y + i * 28 - 15, 460, 26)
		if sel:
			ci.draw_rect(row, Color(1, 1, 1, 0.06))
			ci.draw_rect(Rect2(row.position, Vector2(2, row.size.y)), Gfx.GOLD)
		ci.draw_string(Gfx.bold(), Vector2(row.position.x + 16, y + i * 28 + 3), items[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Gfx.TEXT if sel else Gfx.TEXT_DIM)
		ci.draw_string(Gfx.font(), Vector2(row.position.x + 170, y + i * 28 + 3), items[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Gfx.TEXT if sel else Color(Gfx.TEXT_DIM, 0.95))
	_draw_keys(Vector2(0, 586), [["A / D", "choose difficulty"], ["W / S", "choose mode"], ["ENTER", "go"]], W)
	if game.title_msg != "":
		Gfx.text_c(ci, Gfx.font(), Vector2(W / 2, 616), game.title_msg, 13, Gfx.DANGER)
	else:
		var gs := GameSettings.inst()
		Gfx.text_c(ci, Gfx.font(), Vector2(W / 2, 616), "%s move  ·  %s look  ·  %s sprint  ·  %s use  ·  %s throw  ·  %s ping%s" % [
			gs.move_hint(), gs.look_hint(), gs.hint("p1_sprint"), gs.hint("p1_use"), gs.hint("p1_throw"), gs.hint("p1_ping"),
			"" if gs.using_pad else "  ·  gamepad supported"], 12,
			Color(Gfx.TEXT_DIM, 0.8))
	ci.draw_set_transform(Vector2.ZERO)
