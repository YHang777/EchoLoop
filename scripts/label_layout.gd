class_name LabelLayout
extends Control
## One screen-space layout for every small word over the heist world: ping labels, crewmates'
## name tags, echo loop badges and echo action warnings (presentation only).
## Each frame the FX (ping.gd, echo_marks.gd) hand in requests with a world point; this
## projects them into each player's view, then places them most important first:
##   - a label sits just over its point; if it would touch a label already placed, the HUD's
##     plates (top bar, objective pill, compass, feed, key hints, timeline, a phone's touch
##     zones, the GO banner), a guard's speech bubble, an echo's own tag or a ping edge arrow, it is nudged up, down or sideways
##     (a thin leader line back to its point when it moved far), else it drops to its icon
##     alone, else it is left out;
##   - a name tag never shoves anything: while a warning or a pin label sits on it, it fades.
## Drawn on the overlay's CanvasLayer (2: over the 3D view), in HUD coordinates.

enum { FULL, ICON, HIDDEN }
const PRIO := {"warn": 4, "badge": 3, "pin": 2, "tag": 0}
const GAP := 3.0               # px between two labels
const LEAD := 10.0             # px: moved further than this from its point, a leader line shows
const TAG_FADE := 0.22         # a name tag under a warning / pin label: this alpha

var fx                         # CrewPings (game, heist)
var reqs: Array = []           # this frame's requests (see add)
var placed: Array = []         # the last layout, every view (tests): the requests with "rect", "mode", "view"


func clear() -> void:
	reqs.clear()


## A label for this frame. kind: "warn", "badge", "pin", "tag". o: col (text / disc colour),
## alpha, size (font px), sub (a smaller second line), sub_a, dot (a colour dot before the
## text), icon (the glyph it drops to), lift (px over the projected point), ink (pill colour).
func add(kind: String, world: Vector3, text: String, o := {}) -> void:
	var r := o.duplicate()
	r["kind"] = kind
	r["world"] = world
	r["text"] = text
	r["prio"] = int(PRIO.get(kind, 1))
	reqs.append(r)


## The size of a request's full label and of its icon (HUD px): [Vector2, Vector2].
static func measure(r: Dictionary) -> Array:
	var size := int(r.get("size", 13))
	var kind := String(r["kind"])
	if kind == "badge":
		var d := float(r.get("size", 15))
		return [Vector2(d, d), Vector2(d, d)]
	var w := Gfx.text_w(Gfx.bold(), String(r["text"]), size)
	var h := size + 6.0
	if kind == "tag":
		return [Vector2(w + 4.0, size + 2.0), Vector2(8, 8)]
	if r.has("dot"):
		w += 10.0
	var sub := String(r.get("sub", ""))
	if sub != "" and float(r.get("sub_a", 1.0)) > 0.02:
		w = maxf(w, Gfx.text_w(Gfx.font(), sub, 10) + 4.0)
		h += 11.0
	return [Vector2(w + 14.0, h), Vector2(h, h) if r.has("icon") else Vector2.ZERO]


## Places the requests (each with "at", its screen point, already in `bounds`). Most
## important first; blocks: the rects nothing may cover. Returns the requests with "rect"
## (HUD px), "mode" (FULL / ICON / HIDDEN), "fade" (1, or TAG_FADE for a covered tag).
static func solve(list: Array, blocks: Array, bounds: Rect2) -> Array:
	var order := list.duplicate()
	order.sort_custom(func(a, b): return int(a["prio"]) > int(b["prio"]))
	var taken: Array = []          # [Rect2, kind]
	for r in order:
		var m: Array = measure(r)
		r["fade"] = 1.0
		r["mode"] = HIDDEN
		var at: Vector2 = r["at"]
		var lift := float(r.get("lift", 4.0))
		if String(r["kind"]) == "tag":
			var tr := Rect2(at - Vector2(m[0].x / 2.0, m[0].y + lift), m[0])
			var under := false
			for t in taken:
				if String(t[1]) in ["warn", "pin", "badge"] and (t[0] as Rect2).grow(2.0).intersects(tr):
					under = true
			if under:
				r["fade"] = TAG_FADE
			# a tag stays on its crewmate: at most a row up off a HUD plate (two off other tags),
			# else faded where it is
			for n in 3:
				var off := Vector2(0, -n * (m[0].y + GAP))
				if taken.any(func(t): return String(t[1]) == "tag" and (t[0] as Rect2).intersects(Rect2(tr.position + off, tr.size))):
					continue
				if _free(Rect2(tr.position + off, tr.size), taken, blocks, bounds, true):
					r["rect"] = Rect2(tr.position + off, tr.size)
					r["mode"] = FULL
					break
			if r["mode"] == HIDDEN and bounds.encloses(tr) and not (r.has("rush") and (blocks + taken.map(func(t): return t[0])).any(func(b): return b.intersects(tr))):      # (the Rush: no two names on one spot)
				r["rect"] = tr
				r["mode"] = FULL
				r["fade"] = TAG_FADE
			if r["mode"] == FULL:
				taken.append([r["rect"], "tag"])
			continue
		for mode in [FULL, ICON]:
			var sz: Vector2 = m[0] if mode == FULL else m[1]
			if sz == Vector2.ZERO:
				continue
			var base := Rect2(at - Vector2(sz.x / 2.0, sz.y + lift), sz)
			for off in _offsets(sz):
				var rc := Rect2(base.position + off, sz)
				if _free(rc, taken, blocks, bounds, false):
					r["rect"] = rc
					r["mode"] = mode
					break
			if r["mode"] != HIDDEN:
				taken.append([r["rect"], r["kind"]])
				break
	return order


## Where to try a label, nearest first: on its point, then a row up / down, sideways, further
## out (a grid of steps, ordered once: rows count a little less than columns).
static var _grid: Array = []


static func _offsets(sz: Vector2) -> Array:
	if _grid.is_empty():
		for ky in range(-3, 3):
			for kx in range(-2, 3):
				_grid.append(Vector2(kx, ky))
		_grid.sort_custom(func(a: Vector2, b: Vector2):
			var da := absf(a.x) * 1.3 + absf(a.y) + (0.1 if a.y > 0 else 0.0)
			var db := absf(b.x) * 1.3 + absf(b.y) + (0.1 if b.y > 0 else 0.0)
			return da < db)
	var step := Vector2(maxf(sz.x * 0.5 + 8.0, 26.0), sz.y + GAP)
	var out: Array = []
	for k: Vector2 in _grid:
		out.append(k * step)
	return out


static func _free(rc: Rect2, taken: Array, blocks: Array, bounds: Rect2, tag: bool) -> bool:
	if not bounds.encloses(rc):
		return false
	for b in blocks:
		if (b as Rect2).intersects(rc):
			return false
	if tag:
		return true        # (a tag fades under a label instead of moving)
	for t in taken:
		if (t[0] as Rect2).grow(GAP).intersects(rc):
			return false
	return true


static func _holding(g) -> bool:
	var v = g.local_view()
	return v != null and v.actor != null and v.actor.cop and v.actor.ice > 0


## The HUD's own rects in view `vr` (HUD px): nothing of this layout covers them.
func hud_blocks(vr: Rect2) -> Array:
	var g = fx.game
	var W: float = _hud().W
	var H: float = _hud().H
	var top := 78.0
	if g.hud != null and g.hud.has_method("_top_stack_y"):
		top = g.hud._top_stack_y()
	var out: Array = []
	out.append(Rect2(0, 0, W, top - 4.0))                                  # the top bar's plates
	out.append(Rect2(vr.get_center().x - 175.0, vr.position.y + top - 4.0, 350.0, 54.0))   # compass + objective pill
	out.append(Rect2(0, H - 86.0, W, 86.0))                                 # key hints, captions, timeline
	var now := Gfx.now()
	var rows := 0
	var fw := 0.0
	for e in g.feed:
		if now - float(e["time"]) <= 5.0 and rows < 3:
			rows += 1
			fw = maxf(fw, Gfx.text_w(Gfx.font(), String(e["text"]), 12) + 70.0)
	if rows > 0:
		var fy := 146.0 if Ui.compact else top - 2.0
		out.append(Rect2(0, fy - 6.0, fw, rows * 32.0 + 8.0))              # the feed (top left)
	if now - float(g.get("fx_turn_start") if g.get("fx_turn_start") != null else -99.0) < 1.25:
		out.append(Rect2(W / 2.0 - 210.0, H / 2.0 - 90.0, 420.0, 100.0))   # the GO banner
	if g.level != null and g.level.rush and _holding(g):      # a guard player's "Hold on…" / "Got one!"
		out.append(Rect2(W / 2.0 - 150.0, H * RushPvpUi.big_y() - 34.0, 300.0, 84.0))
	if g.hud != null and g.hud.has_method("touch_zones"):
		for z in g.hud.touch_zones().values():
			out.append(z)
	return out


## heist3d's own world words in view v (guards' speech bubbles, the echoes' "A1" / "B ×2"
## tags) and the ping edge arrows: the layout's labels keep off them.
func world_blocks(v) -> Array:
	var out: Array = []
	var h = fx.heist
	if h == null:
		return out
	var words: Array = []
	if "_guards" in h:
		for n in h._guards:
			if n is Dictionary:
				words.append(n.get("bubble"))
	if "_chars" in h:
		for id in h._chars:
			var a = h._chars[id].get("actor")
			if a != null and is_instance_valid(a) and a.is_ghost:
				words.append(h._chars[id].get("tag"))
	for b in words:
		if b == null or not is_instance_valid(b) or not (b as Label3D).is_visible_in_tree() or (b as Label3D).text == "" \
				or (b as Label3D).modulate.a < 0.15:
			continue
		if (b as Label3D).has_meta("speech_bg"):      # a guard's line on its bubble (SpeechBubble): its real size
			var br := SpeechBubble.screen_rect(b as Label3D, v)
			if br.has_area():
				out.append(br)
			continue
		var s: Vector3 = v.to_screen((b as Label3D).global_position)
		if s.z < 0.0:
			continue
		var w := Gfx.text_w(Gfx.bold(), (b as Label3D).text, 13) + 8.0
		out.append(Rect2(s.x - w / 2.0, s.y - 11.0, w, 22.0))
	var area := Rect2(Vector2.ZERO, Vector2(_hud().W, _hud().H))
	for p in fx.pins:
		var info: Dictionary = fx.arrow_for(p, v, area)
		if not info.is_empty():
			var at: Vector2 = info["at"]
			out.append(Rect2(at - Vector2(32, 32), Vector2(64, 64)))
			var lp: Vector2 = (at - info["dir"] * 33.0).clamp(CrewPings.arrow_area(area).position, CrewPings.arrow_area(area).end)
			out.append(Rect2(lp - Vector2(40, 9), Vector2(80, 18)))
	return out


func shown() -> bool:
	var g = fx.game if fx != null else null
	if g == null or g.state != g.State.PLAYING or g.get("tablet_up") == true or g.pause_open or g.settings_open \
			or not g.confirm.is_empty() or (fx.heist != null and fx.heist.hide_all_actors):
		return false
	return true


func _draw() -> void:
	placed.clear()
	if reqs.is_empty() or not shown():
		return
	for v in fx.game.views:
		if not v.active or v.cam == null or not v.cam.is_inside_tree():
			continue
		var vr: Rect2 = v.rect
		var list: Array = []
		for r0 in reqs:
			var s: Vector3 = v.to_screen(r0["world"])
			if s.z < 0.0:
				continue
			var at := Vector2(s.x, s.y)
			if not vr.grow(-4.0).has_point(at):
				continue
			var r: Dictionary = r0.duplicate()
			r["at"] = at
			list.append(r)
		if list.is_empty():
			continue
		var out := solve(list, hud_blocks(vr) + world_blocks(v), vr)
		for r in out:
			r["view"] = v
			placed.append(r)
		# drawn lowest first so the warnings end up on top
		for i in range(out.size() - 1, -1, -1):
			_draw_one(out[i])


func _draw_one(r: Dictionary) -> void:
	if int(r["mode"]) == HIDDEN:
		return
	var rc: Rect2 = r["rect"]
	var a := float(r.get("alpha", 1.0)) * float(r["fade"])
	if a <= 0.01:
		return
	var col: Color = r.get("col", Color.WHITE)
	var ink: Color = r.get("ink", Color(0.05, 0.07, 0.12))
	var kind := String(r["kind"])
	var at: Vector2 = r["at"]
	var lift := float(r.get("lift", 4.0))
	# a leader line back to its point when it had to move
	var home := at - Vector2(0, lift)
	var edge := Vector2(clampf(home.x, rc.position.x, rc.end.x), clampf(home.y, rc.position.y, rc.end.y))
	if edge.distance_to(home) > LEAD and kind != "tag":
		draw_line(home, edge, Color(col, 0.55 * a), 1.5, true)
		draw_circle(home, 2.0, Color(col, 0.7 * a))
	var size := int(r.get("size", 13))
	if kind == "tag":
		var p := Vector2(rc.position.x + 2.0, rc.end.y - 3.0)
		draw_string_outline(Gfx.bold(), p, String(r["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(ink, 0.85 * a))
		draw_string(Gfx.bold(), p, String(r["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, a))
		return
	if kind == "badge":
		var c := rc.get_center()
		var rad := rc.size.x / 2.0
		draw_circle(c, rad + 1.5, Color(ink, 0.8 * a))
		draw_circle(c, rad, Color(col, a))
		draw_circle(c + Vector2(-rad * 0.35, -rad * 0.4), rad * 0.22, Color(1, 1, 1, 0.45 * a))
		Gfx.text_c(self, Gfx.bold(), c + Vector2(0, 0.5), String(r["text"]), maxi(int(rad * 1.3), 8), Color(ink, a))
		return
	var rad := minf(rc.size.y / 2.0, 9.0)
	if int(r["mode"]) == ICON:
		var c := rc.get_center()
		draw_circle(c, rc.size.y / 2.0, Color(ink, 0.78 * a))
		draw_arc(c, rc.size.y / 2.0, 0.0, TAU, 20, Color(col, 0.7 * a), 1.2, true)
		Gfx.text_c(self, Gfx.bold(), c, String(r.get("icon", "")), 11, Color(col, a))
		return
	Ui.rrect(self, rc, Color(ink, 0.74 * a), rad, Color(col, 0.45 * a), 1.0)
	var x := rc.position.x + 7.0
	var y := rc.position.y + size + 1.5
	if r.has("dot"):
		draw_circle(Vector2(x + 3.5, rc.position.y + 3.0 + size / 2.0), 3.5, Color(r["dot"], a))
		x += 10.0
	draw_string(Gfx.bold(), Vector2(x, y), String(r["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, a))
	var sub := String(r.get("sub", ""))
	var sa := float(r.get("sub_a", 1.0)) * a
	if sub != "" and sa > 0.02:
		draw_string(Gfx.font(), Vector2(rc.position.x + 7.0, y + 11.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
			Color(r.get("sub_col", col), sa))


## Hud by path, not class name (scripts/web_loader.gd: the 3D view compiles apart from the HUD
## in the browser's start-up).
static func _hud() -> Script:
	return load("res://scripts/hud.gd")
