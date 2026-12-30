class_name MenuPeek
extends CanvasLayer
## The crew peeks in on the title screen (presentation only: reads the game, writes nothing).
##
## Every so often one of the egg crew leans in from a screen edge (the right side, the top,
## hanging upside down, or the bottom), looks over at the menu, blinks, waves a mitten and ducks
## back out. It never covers a button: a spot is used only if the egg (and its waving mitten)
## stays clear of every hit rect the HUD drew last frame (Hud._mhits) and of the wordmark.
##  - Reduce motion (Ui.calm_motion): no slide, no wave; the egg fades in, blinks, fades out.
##  - Ui.lite (phones, the browser on a built-in GPU): rarer, and no satin shading. The layer
##    sits above the browser's still title shot (game.gd, layer 120), so a peek redraws only
##    itself, never the title; a shot is not taken while an egg is showing.
##  - Off while anything sits over the title (settings, a prompt, the online rooms, the
##    hideout, the guide's question, a deal or a load) and in bot / test runs unless forced.

const DUR := 2.8          # s, one peek: in 0.45, look / blink / wave, duck back over the last 0.45
const IN := 0.45
const OUT := 0.45
const FIRST := 3.5        # s on the title before the first peek
const GAP := Vector2(9.0, 16.0)          # s between peeks
const GAP_LITE := Vector2(18.0, 30.0)
const SEATS := ["A", "B", "C", "D"]

var game: Node
var auto := true          # false: only force() starts a peek (bots, tests, screenshots)
var _c: Control
var _rng := RandomNumberGenerator.new()     # its own: never the sim's
var _on := false          # a peek is showing
var _t := 0.0             # s into the current peek
var _wait := FIRST        # s until the next one
var _spot := {}           # {"edge", "pos" (shown), "hide", "rot", "ry"}
var _seat := "A"
var _last_edge := ""
var _drawn := false       # something is on the layer (one clearing redraw after a peek)


func _ready() -> void:
	layer = 121
	_rng.randomize()
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE      # never takes a click or a tap
	_c.draw.connect(_draw_peek)
	add_child(_c)
	if game != null and (game.get("bot_driven") == true or game.get("test_mode") == true):
		auto = false


## True while an egg is on screen (the browser's still title shot waits for it to go).
func showing() -> bool:
	return _on


## Starts a peek now at `edge` ("right", "top", "bottom", or "" for any free one).
## Returns false if no spot is clear of the buttons.
func force(edge := "", seat := "") -> bool:
	var s := _pick(edge)
	if s.is_empty():
		return false
	_start(s, seat)
	return true


## Where the egg is `t` s into the peek: [centre, alpha] (calm motion: no slide, a fade).
func pose(t: float) -> Array:
	var shown: Vector2 = _spot.get("pos", Vector2.ZERO)
	var hide: Vector2 = _spot.get("hide", shown)
	var k := 1.0
	if t < IN:
		k = Ui.ease_out_back(clampf(t / IN, 0.0, 1.0), 1.4)
	elif t > DUR - OUT:
		var x := clampf((t - (DUR - OUT)) / OUT, 0.0, 1.0)
		k = 1.0 - x * x * (1.5 - 0.5 * x)      # a quick duck: slow first, then gone
	if Ui.calm_motion:
		var a := clampf(minf(t / 0.35, (DUR - t) / 0.35), 0.0, 1.0)
		return [shown, a]
	return [hide.lerp(shown, k), 1.0]


## The screen-space box the shown egg (and its mitten) can cover, clipped to the screen.
func rect_of(s: Dictionary) -> Rect2:
	var ry: float = s["ry"]
	var rx := ry * 0.82
	var pts: Array = [Vector2(-rx * 1.75, -ry * 1.12), Vector2(rx * 1.75, -ry * 1.12), Vector2(-rx * 1.75, ry),
		Vector2(rx * 1.75, ry)]
	var r := Rect2(s["pos"] + (pts[0] as Vector2).rotated(s["rot"]), Vector2.ZERO)
	for p in pts:
		r = r.expand(s["pos"] + (p as Vector2).rotated(s["rot"]))
	return r.intersection(Rect2(Vector2.ZERO, _size()))


func _size() -> Vector2:
	return _c.get_viewport_rect().size if _c != null and _c.is_inside_tree() else Vector2(Hud.W, Hud.H)


## The title is up with nothing over it.
func _title_free() -> bool:
	if game == null or game.level == null or game.state != game.State.TITLE:
		return false
	if game.settings_open or not game.confirm.is_empty() or game.intro != null or game.dealing != "":
		return false
	if game.get("pause_open") == true:
		return false
	if game.online_ui != null and game.online_ui.visible:
		return false
	if game.prog != null and game.prog.ui_blocking():
		return false
	var de = _demo_end()
	if de != null and float(de.shown_at) >= 0.0:
		return false
	var hw = game.get("hideout_world")
	if hw != null and hw.active:
		return false
	if game.guide != null and game.guide.get("asking") == true:
		return false
	if game.curtain != null and game.curtain.is_up():
		return false
	return game.hud != null and (game.hud.visible or game.get("_snap_on") == true)


func _process(delta: float) -> void:
	var free := _title_free()
	if _on:
		var t0 := _t
		_t += minf(delta, 0.05)
		if t0 < 1.05 and _t >= 1.05 and free and game != null and game.has_method("_play_ui"):
			game._play_ui("peek_boop")      # the wave: a tiny, very quiet boop (Interface volume)
		if not free or _t >= DUR:
			_on = false
			_wait = _next_gap()
		_c.queue_redraw()
		_drawn = _on
		return
	if _drawn:
		_drawn = false
		_c.queue_redraw()
	if not free:
		_wait = maxf(_wait, FIRST)
		return
	if not auto or (game.get("title_scene") != null and game.title_scene.visible):
		return      # (the whole crew already stands on the title: no second blue egg at the edge)
	_wait -= delta
	if _wait <= 0.0:
		if not force():
			_wait = _next_gap()


func _next_gap() -> float:
	var g := GAP_LITE if Ui.lite else GAP
	return _rng.randf_range(g.x, g.y)


func _start(s: Dictionary, seat: String) -> void:
	_spot = s
	_last_edge = s["edge"]
	_seat = seat if seat != "" else SEATS[_rng.randi() % SEATS.size()]
	_t = 0.0
	_on = true
	_drawn = true
	_c.queue_redraw()


## The spots along the free edges, in an order that avoids the edge used last.
func _candidates() -> Array:
	var sz := _size()
	var ry := clampf(sz.y * (0.085 if not Ui.compact else 0.1), 30.0, 62.0)
	var rx := ry * 0.82
	var out: Array = []
	# the right edge: upright, leaning in round the frame (one eye in view), waving with the near mitten
	var ys: Array = [0.36, 0.46, 0.3] if not Ui.compact else [0.24, 0.32]
	for f in ys:
		var y: float = sz.y * f
		out.append({"edge": "right", "pos": Vector2(sz.x + rx * 0.18, y), "hide": Vector2(sz.x + rx * 2.6, y), "rot": -0.38,
			"ry": ry, "side": -1.0})
	# the top: hanging upside down
	var xs: Array = [0.52, 0.47, 0.58] if not Ui.compact else [0.72, 0.62, 0.84]
	for f in xs:
		var x: float = sz.x * f
		out.append({"edge": "top", "pos": Vector2(x, ry * (0.25 if not Ui.compact else 0.12)), "hide": Vector2(x, -ry * 1.4),
			"rot": PI, "ry": ry, "side": 1.0})
	# the bottom: a smaller one pops its head up under the job cards (a phone's cards fill it)
	if not Ui.compact:
		var r2 := ry * 0.8
		for f in [0.8, 0.66, 0.9]:
			var x: float = sz.x * f
			out.append({"edge": "bottom", "pos": Vector2(x, sz.y - r2 * 0.02), "hide": Vector2(x, sz.y + r2 * 1.35), "rot": 0.0,
				"ry": r2, "side": 1.0})
	return out


## What must stay uncovered: every button / card / key the HUD drew, and the wordmark.
func _keep_out() -> Array:
	var out: Array = []
	if game != null and game.hud != null:
		var mh: Dictionary = game.hud.get("_mhits") if game.hud.get("_mhits") != null else {}
		for k in mh:
			for h in mh[k]:
				if h is Array and not h.is_empty() and h[0] is Rect2:
					out.append((h[0] as Rect2).grow(10.0))
	var de = _demo_end()      # the browser demo's store chip on the title
	if de != null and de._chip.size.x > 0.0 and de._c != null:
		out.append((de._c.get_global_transform_with_canvas() * (de._chip as Rect2)).grow(10.0))
	var sz := _size()
	if Ui.compact:
		out.append(Rect2(0, 0, minf(sz.x * 0.5, 420.0), 70))
	else:
		var oy := floorf((sz.y - Gfx.DESIGN.y) / 2.0)
		out.append(Rect2(40, 30 + oy, 440, 130))       # the wordmark and its line
		out.append(Rect2(sz.x - 420, 0, 420, 130))     # the top-right corner (the hideout / rank card)
		out.append(Rect2(0, sz.y - 130, sz.x * 0.55, 130))     # the footer keys and the title notice
	return out


var _de_looked := false
var _de: Node = null


## The browser demo's end screen (scripts/demo_end.gd), if this build has one.
func _demo_end():
	if not _de_looked and game != null:
		_de_looked = true
		for c in game.get_children():
			if c.get("shown_at") != null and c.get("_chip") != null:
				_de = c
	return _de if is_instance_valid(_de) else null


func _pick(edge: String) -> Dictionary:
	var keep := _keep_out()
	var cands := _candidates().filter(func(s): return edge == "" or s["edge"] == edge)
	var fresh := cands.filter(func(s): return s["edge"] != _last_edge)
	var pool: Array = fresh if not fresh.is_empty() and edge == "" else cands
	pool.shuffle()
	pool.append_array(cands)
	for s in pool:
		var r := rect_of(s)
		var clear := r.size.x > 4.0
		for k in keep:
			if r.intersects(k):
				clear = false
				break
		if clear:
			return s
	return {}


# ---------------------------------------------------------------- drawing

func _draw_peek() -> void:
	if not _on or _spot.is_empty():
		return
	var p := pose(_t)
	var a: float = p[1]
	if a <= 0.01:
		return
	var rot: float = _spot["rot"]
	var c: Vector2 = p[0]
	var look := (_size() * Vector2(0.35, 0.5) - c).rotated(-rot).normalized()
	_c.draw_set_transform(c, rot, Vector2.ONE)
	egg(_c, _spot["ry"], Gfx.PLAYER.get(_seat, Gfx.TEXT), a, look, _blink(_t), _wave(_t), not Ui.lite,
		float(_spot.get("side", 1.0)), absf(rot) > 2.0)
	_c.draw_set_transform(Vector2.ZERO)


## 0 open .. 1 shut: two blinks while it looks.
func _blink(t: float) -> float:
	for b in [0.95, 1.95]:
		var x: float = (t - b) / 0.16
		if x >= 0.0 and x <= 1.0:
			return sin(x * PI)
	return 0.0


## The mitten: -1 not shown, else 0..1 into the wave (none under Reduce motion).
func _wave(t: float) -> float:
	if Ui.calm_motion or t < 1.05 or t > 2.2:
		return -1.0
	return (t - 1.05) / 1.15


## Half the egg's width at height y (an egg: a little fuller below the middle).
static func _hw(y: float, rx: float, ry: float) -> float:
	var v := clampf(y / ry, -1.0, 1.0)
	return rx * sqrt(maxf(0.0, 1.0 - v * v)) * (1.0 + 0.08 * v)


## A horizontal band of the egg between y0 and y1 (y0 < y1), as a polygon.
static func _band(y0: float, y1: float, rx: float, ry: float, grow := 1.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 7
	for i in n + 1:
		var y := lerpf(y0, y1, float(i) / n)
		pts.append(Vector2(-_hw(y, rx, ry) * grow, y))
	for i in n + 1:
		var y := lerpf(y1, y0, float(i) / n)
		pts.append(Vector2(_hw(y, rx, ry) * grow, y))
	return pts


## One of the crew, drawn flat in the cute toy style (no ink lines): a striped egg in the seat's
## colour with the mask band, big glossy eyes, blush, a knit beanie with a pompom, and a
## floating mitten. Local space: centre at 0, `ry` half its height, head up (-y).
## `side`: which side the mitten waves on (-1 left); `hang`: drawn upside down (the smile flips
## so it still smiles on screen).
static func egg(ci: CanvasItem, ry: float, col: Color, a: float, look: Vector2, blink: float, wave: float, shade := true,
		side := 1.0, hang := false) -> void:
	var rx := ry * 0.82
	var body := PackedVector2Array()
	for i in 32:
		var t := TAU * i / 32.0
		body.append(Vector2(rx * cos(t) * (1.0 + 0.08 * sin(t)), ry * sin(t)))
	var ink := Color(0.1, 0.11, 0.15, a)
	ci.draw_colored_polygon(body, Color(col, a))
	# the knitted stripes, like the 3D crew: cream and the seat colour in turn below the mask
	var stripe := Color(Cute.CREAM, a)      # the crew's painted cream stripes (Cute._thief_palette)
	var y := -ry * 0.04
	var k := 0
	while y < ry:
		var y1 := minf(y + ry * 0.15, ry)
		if k % 2 == 0:
			ci.draw_colored_polygon(_band(y, y1, rx, ry), stripe)
		y = y1
		k += 1
	if shade:
		# soft form: a shaded crescent on the far side, a deeper belly and a glossy sheen
		var cres := PackedVector2Array()
		for i in 13:
			var t := lerpf(-PI / 2.0, PI / 2.0, i / 12.0)
			cres.append(Vector2(rx * cos(t) * (1.0 + 0.08 * sin(t)), ry * sin(t)))
		for i in 13:
			var t := lerpf(PI / 2.0, -PI / 2.0, i / 12.0)
			cres.append(Vector2(rx * 0.62 * cos(t) + rx * 0.18 * cos(t), ry * sin(t)))
		ci.draw_colored_polygon(cres, Color(0.05, 0.04, 0.12, 0.16 * a))
		ci.draw_colored_polygon(_band(ry * 0.8, ry * 0.995, rx, ry), Color(0.05, 0.04, 0.12, 0.14 * a))
		_oval(ci, Vector2(-rx * 0.6, ry * 0.2), Vector2(rx * 0.1, ry * 0.2), Color(1, 1, 1, 0.22 * a))
		_oval(ci, Vector2(-rx * 0.62, ry * 0.46), Vector2(rx * 0.05, ry * 0.05), Color(1, 1, 1, 0.22 * a))
	var edge := body.duplicate()
	edge.append(body[0])
	ci.draw_polyline(edge, Color(col.darkened(0.3), a), 1.6, true)      # a soft anti-aliased rim
	if shade:
		# a thin cool rim light on the lit side, so the egg reads on the dark menu
		var rim := PackedVector2Array()
		for i in 12:
			var t := lerpf(PI * 0.62, PI * 1.38, i / 11.0)
			rim.append(Vector2(rx * 0.97 * cos(t) * (1.0 + 0.08 * sin(t)), ry * 0.97 * sin(t)))
		ci.draw_polyline(rim, Color(1, 1, 1, 0.35 * a), 1.5, true)
	# the mask band across the eyes, with a soft sheen along its top
	ci.draw_colored_polygon(_band(-ry * 0.48, -ry * 0.1, rx, ry, 1.01), ink)
	ci.draw_colored_polygon(_band(-ry * 0.47, -ry * 0.43, rx * 0.8, ry), Color(1, 1, 1, 0.08 * a))
	# eyes: big, glossy, looking at the menu; a blink squeezes them shut
	var open := 1.0 - blink
	for sx in [-1.0, 1.0]:
		var ec := Vector2(sx * rx * 0.36, -ry * 0.29)
		var er := Vector2(rx * 0.26, ry * 0.22 * maxf(open, 0.12))
		_oval(ci, ec, er, Color(1, 1, 1, a))
		if open > 0.35:
			var pc := ec + look * rx * 0.07
			var iris := col.darkened(0.35).lerp(Cute.INK, 0.25)
			_oval(ci, pc, Vector2(rx * 0.16, ry * 0.15 * open), Color(iris, a))
			_oval(ci, pc + Vector2(0, ry * 0.04 * open), Vector2(rx * 0.11, ry * 0.08 * open), Color(iris.lightened(0.3), a))
			_oval(ci, pc, Vector2(rx * 0.085, ry * 0.085 * open), Color(Cute.INK, a))
			ci.draw_circle(pc + Vector2(-rx * 0.06, -ry * 0.06), rx * 0.06, Color(1, 1, 1, 0.97 * a))
			ci.draw_circle(pc + Vector2(rx * 0.05, ry * 0.05), rx * 0.028, Color(1, 1, 1, 0.85 * a))
		else:
			ci.draw_arc(ec + Vector2(0, -er.y), er.x * 0.9, PI * 0.15, PI * 0.85, 10, Color(1, 1, 1, a), 2.2, true)     # a happy shut-eye curve
	# blush, a little mouth (open with a tongue while it waves)
	for sx in [-1.0, 1.0]:
		_oval(ci, Vector2(sx * rx * 0.56, ry * 0.0), Vector2(rx * 0.15, ry * 0.065), Color(1.0, 0.52, 0.6, 0.6 * a))
		ci.draw_circle(Vector2(sx * rx * 0.52, -ry * 0.015), rx * 0.03, Color(1, 1, 1, 0.45 * a))
	var dir := -1.0 if hang else 1.0          # hanging: the mouth flips so it still smiles on screen
	var m0 := Vector2(0, ry * (0.09 if hang else 0.0))
	var mw := rx * 0.12
	var mh := ry * (0.085 if wave >= 0.0 else 0.05)
	var mouth := PackedVector2Array()
	for i in 11:
		var t := PI * i / 10.0
		mouth.append(m0 + Vector2(cos(t) * mw, sin(t) * mh * dir))
	ci.draw_colored_polygon(mouth, Color(0.32, 0.08, 0.12, a))
	if wave >= 0.0:
		_oval(ci, m0 + Vector2(0, mh * 0.62 * dir), Vector2(mw * 0.55, mh * 0.32), Color(1.0, 0.5, 0.58, a))
	# the knit beanie (the body colour, deeper): curved ribs, a cream ribbed cuff, a fluffy pompom
	var hat := col.darkened(0.22)
	ci.draw_colored_polygon(_band(-ry * 1.0, -ry * 0.6, rx, ry, 1.05), Color(hat, a))
	var w0 := _hw(-ry * 0.62, rx, ry)
	for i in 7:
		var u := lerpf(-0.82, 0.82, i / 6.0)
		var rib := PackedVector2Array()
		for j2 in 5:
			var yy := lerpf(-ry * 0.62, -ry * 0.95, j2 / 4.0)
			rib.append(Vector2(u * w0 * 1.05 * _hw(yy, rx, ry) / w0, yy))
		ci.draw_polyline(rib, Color(hat.darkened(0.2), 0.7 * a), 1.3, true)
	if shade:
		_oval(ci, Vector2(-rx * 0.38, -ry * 0.84), Vector2(rx * 0.16, ry * 0.07), Color(1, 1, 1, 0.18 * a))
	var brim := _band(-ry * 0.66, -ry * 0.5, rx, ry, 1.08)
	ci.draw_colored_polygon(brim, Color(Cute.CREAM.darkened(0.04), a))
	for i in 9:
		var x := lerpf(-rx * 0.78, rx * 0.78, i / 8.0)
		ci.draw_line(Vector2(x, -ry * 0.645), Vector2(x, -ry * 0.515), Color(Cute.CREAM.darkened(0.18), a), 1.2, true)
	var pp := Vector2(0, -ry * 1.06)
	var pr := ry * 0.16
	for i in 8:
		var t := TAU * i / 8.0
		ci.draw_circle(pp + Vector2(cos(t), sin(t)) * pr * 0.72, pr * 0.42, Color(Cute.CREAM.darkened(0.08), a))
	ci.draw_circle(pp, pr * 0.85, Color(Cute.CREAM, a))
	ci.draw_circle(pp + Vector2(-pr * 0.3, -pr * 0.3), pr * 0.32, Color(1, 1, 1, 0.35 * a))
	# the mitten: up beside the head, waving
	if wave >= 0.0:
		var up := clampf(minf(wave / 0.15, (1.0 - wave) / 0.15), 0.0, 1.0)
		var sw := sin(wave * TAU * 3.0) * 0.45 * side
		var pivot := Vector2(rx * 1.32 * side, ry * 0.12)     # (far enough out that the wave clears the eyes)
		var m := pivot + Vector2(0, -ry * 0.72 * up).rotated(sw * up)
		var mc := Art.GRAPHITE.lightened(0.2)      # the graphite heist gloves, a cuff in the body colour
		var rot := sw * up
		var cuff := m + Vector2(0, ry * 0.2).rotated(rot)
		_oval(ci, cuff, Vector2(rx * 0.19, ry * 0.08), Color(col, a))
		_oval(ci, cuff + Vector2(0, -ry * 0.015).rotated(rot), Vector2(rx * 0.15, ry * 0.035), Color(col.lightened(0.25), a))
		# the mitten: a rounded paw, a thumb out to the side, a soft sheen and a stitched seam
		_oval(ci, m + Vector2(rx * 0.21 * side, ry * 0.05).rotated(rot), Vector2(rx * 0.09, ry * 0.085), Color(mc.darkened(0.1), a))
		_oval(ci, m, Vector2(rx * 0.24, ry * 0.22), Color(mc, a))
		_oval(ci, m + Vector2(0, ry * 0.07).rotated(rot), Vector2(rx * 0.2, ry * 0.12), Color(mc.darkened(0.14), 0.6 * a))
		_oval(ci, m + Vector2(-rx * 0.07, -ry * 0.09).rotated(rot), Vector2(rx * 0.09, ry * 0.06), Color(1, 1, 1, 0.22 * a))
		for f in [-1.0, 1.0]:
			var f0 := m + Vector2(f * rx * 0.06, -ry * 0.2).rotated(rot)
			var f1 := m + Vector2(f * rx * 0.06, -ry * 0.07).rotated(rot)
			ci.draw_line(f0, f1, Color(mc.darkened(0.3), 0.8 * a), 1.2, true)     # finger seams
		ci.draw_arc(m, ry * 0.215, 0.0, TAU, 22, Color(1, 1, 1, 0.28 * a), 1.3, true)     # a rim: it reads on the dark


static func _oval(ci: CanvasItem, c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 18:
		var t := TAU * i / 18.0
		pts.append(c + Vector2(cos(t) * r.x, sin(t) * r.y))
	ci.draw_colored_polygon(pts, col)
