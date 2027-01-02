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
	loaf(_c, _spot["ry"], Gfx.PLAYER.get(_seat, Gfx.TEXT), a, look, _blink(_t), _wave(_t), not Ui.lite,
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


## The loaf's outline at angle t (0 right, clockwise): wide and flat-topped, fuller below.
static func _rim(t: float, rx: float, ry: float) -> Vector2:
	var c := cos(t)
	var s := sin(t)
	return Vector2(signf(c) * pow(absf(c), 0.8) * rx * (0.94 + 0.1 * s), signf(s) * pow(absf(s), 0.85) * ry * (0.8 if s < 0.0 else 1.0))


## Half its width at height y.
static func _hw(y: float, rx: float, ry: float) -> float:
	var v := clampf(y / (ry * (0.8 if y < 0.0 else 1.0)), -1.0, 1.0)
	var s := signf(v) * pow(absf(v), 1.0 / 0.85)
	return rx * pow(maxf(0.0, 1.0 - s * s), 0.4) * (0.94 + 0.1 * s)


## A horizontal band of the body between y0 and y1 (y0 < y1), as a polygon.
static func _band(y0: float, y1: float, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		var y := lerpf(y0, y1, i / 5.0)
		pts.append(Vector2(-_hw(y, rx, ry), y))
	for i in 6:
		var y := lerpf(y1, y0, i / 5.0)
		pts.append(Vector2(_hw(y, rx, ry), y))
	return pts


## One of the crew, drawn flat: the loaf raccoon (scripts/loaf.gd) in a striped jumper of the
## seat's colour and a beanie, eyes far apart and looking two ways, and a paw on a long arm.
## Local space: centre at 0, `ry` half its height, head up (-y). `side`: which side the paw waves
## on (-1 left); `hang`: drawn upside down (the smile flips so it still smiles on screen).
static func loaf(ci: CanvasItem, ry: float, col: Color, a: float, look: Vector2, blink: float, wave: float, shade := true,
		side := 1.0, hang := false) -> void:
	var rx := ry * 0.98
	var fur := Color(Loaf.FUR, a)
	var cream := Color(Loaf.CREAM, a)
	var dark := Color(Loaf.DARK, a)
	for sx in [-1.0, 1.0]:      # the ears, behind the head
		var e := Vector2(sx * rx * 0.62, -ry * 0.76)
		var ear := PackedVector2Array([e + Vector2(-rx * 0.2, ry * 0.2), e + Vector2(-rx * 0.14, -ry * 0.1), e + Vector2(sx * rx * 0.05, -ry * 0.24),
			e + Vector2(rx * 0.14, -ry * 0.1), e + Vector2(rx * 0.2, ry * 0.2)])
		ci.draw_colored_polygon(ear, fur)
		_oval(ci, e + Vector2(sx * rx * 0.01, -ry * 0.02), Vector2(rx * 0.085, ry * 0.12), dark)
	var body := PackedVector2Array()
	for i in 40:
		body.append(_rim(TAU * i / 40.0, rx, ry))
	ci.draw_colored_polygon(body, fur)
	# the jumper: cream and the seat's colour in turn
	var y := ry * 0.16
	ci.draw_colored_polygon(_band(y, ry * 0.995, rx, ry), Color(col, a))
	for k in 3:
		ci.draw_colored_polygon(_band(y + ry * (0.1 + 0.27 * k), y + ry * (0.235 + 0.27 * k), rx, ry), cream)
	# the face: cream brows, the mask, a cream muzzle
	for sx in [-1.0, 1.0]:
		_oval(ci, Vector2(sx * rx * 0.43, -ry * 0.22), Vector2(rx * 0.5, ry * 0.31), cream)
	for sx in [-1.0, 1.0]:
		_oval(ci, Vector2(sx * rx * 0.44, -ry * 0.2), Vector2(rx * 0.46, ry * 0.235), dark)
	_oval(ci, Vector2(0, -ry * 0.58), Vector2(rx * 0.07, ry * 0.19), Color(Loaf.FUR.darkened(0.35), a))
	_oval(ci, Vector2(0, ry * 0.05), Vector2(rx * 0.3, ry * 0.15), cream)
	if shade:
		ci.draw_colored_polygon(_band(ry * 0.8, ry * 0.995, rx, ry), Color(0.05, 0.04, 0.12, 0.14 * a))
		_oval(ci, Vector2(-rx * 0.72, ry * 0.42), Vector2(rx * 0.06, ry * 0.16), Color(1, 1, 1, 0.22 * a))
		var lit := PackedVector2Array()
		for i in 12:
			lit.append(_rim(lerpf(PI * 0.62, PI * 1.38, i / 11.0), rx * 0.98, ry * 0.98))
		ci.draw_polyline(lit, Color(1, 1, 1, 0.3 * a), 1.5, true)
	var edge := body.duplicate()
	edge.append(body[0])
	ci.draw_polyline(edge, Color(0.16, 0.14, 0.19, 0.55 * a), 1.4, true)
	# the eyes: one looks where it should, the other has its own plans
	var open := 1.0 - blink
	for sx in [-1.0, 1.0]:
		var ec := Vector2(sx * rx * 0.47, -ry * 0.24)
		var r := ry * (0.15 if sx < 0.0 else 0.165)
		_oval(ci, ec, Vector2(r, r * maxf(open, 0.1)), Color(1, 1, 1, a))
		if open > 0.35:
			var pc := ec + look * r * 0.35 + (Vector2.ZERO if sx < 0.0 else Vector2(-r * 0.15, -r * 0.3))
			_oval(ci, pc, Vector2(r * 0.46, r * 0.46 * open), Color(Cute.INK, a))
			ci.draw_circle(pc + Vector2(-r * 0.15, -r * 0.17), r * 0.14, Color(1, 1, 1, a))
	_oval(ci, Vector2(0, -ry * 0.08), Vector2(rx * 0.1, ry * 0.07), Color(Cute.INK, a))
	# the mouth: a straight line; open with two buck teeth while it waves
	var m0 := Vector2(0, ry * 0.07)
	if wave >= 0.0:
		var dir := -1.0 if hang else 1.0
		var mouth := PackedVector2Array()
		for i in 11:
			var t := PI * i / 10.0
			mouth.append(m0 + Vector2(cos(t) * rx * 0.14, sin(t) * ry * 0.12 * dir))
		ci.draw_colored_polygon(mouth, Color(0.25, 0.06, 0.1, a))
		for sx in [-1.0, 1.0]:
			ci.draw_rect(Rect2(m0 + Vector2(sx * rx * 0.033 - rx * 0.029, 0.0 if dir > 0.0 else -ry * 0.05), Vector2(rx * 0.058, ry * 0.05)), Color(1, 1, 0.97, a))
	else:
		ci.draw_line(m0 - Vector2(rx * 0.06, 0), m0 + Vector2(rx * 0.06, 0), Color(Cute.INK, a), maxf(1.4, ry * 0.03), true)
	# the beanie, too small for the head
	var hat := col.darkened(0.2)
	var hc := Vector2(0, -ry * 0.8)
	var dome := PackedVector2Array()
	for i in 15:
		var t := PI + PI * i / 14.0
		dome.append(hc + Vector2(cos(t) * rx * 0.4, sin(t) * ry * 0.3))
	ci.draw_colored_polygon(dome, Color(hat, a))
	for i in 4:
		var u := lerpf(-0.6, 0.6, i / 3.0)
		ci.draw_line(hc + Vector2(u * rx * 0.4, -ry * 0.02), hc + Vector2(u * rx * 0.28, -ry * 0.25 * sqrt(1.0 - u * u)), Color(hat.darkened(0.2), 0.7 * a), 1.3, true)
	Gfx.rrect(ci, Rect2(hc + Vector2(-rx * 0.43, -ry * 0.07), Vector2(rx * 0.86, ry * 0.14)), Color(Loaf.CREAM.darkened(0.04), a), ry * 0.07)
	ci.draw_circle(hc + Vector2(0, -ry * 0.34), ry * 0.09, cream)
	# a long arm and a paw, waving
	if wave >= 0.0:
		var up := clampf(minf(wave / 0.15, (1.0 - wave) / 0.15), 0.0, 1.0)
		var sh := Vector2(rx * 0.9 * side, ry * 0.35)
		var paw := sh + Vector2(rx * 0.42 * side, ry * 0.2 - ry * 0.85 * up) + Vector2(sin(wave * TAU * 3.0) * rx * 0.14 * up, 0)
		var elbow := sh + Vector2(rx * 0.42 * side, ry * 0.06)
		var arm := PackedVector2Array()
		for i in 11:
			var t := i / 10.0
			arm.append(sh.lerp(elbow, t).lerp(elbow.lerp(paw, t), t))
		var w := ry * 0.19
		ci.draw_polyline(arm, Color(col, a), w, true)
		for k in [2, 5]:
			ci.draw_line(arm[k], arm[k + 1], cream, w, true)
		ci.draw_line(arm[8], arm[9], cream, w * 1.15, true)
		_oval(ci, paw + Vector2(-rx * 0.13 * side, ry * 0.02), Vector2(rx * 0.055, ry * 0.07), Color(Loaf.DARK.lightened(0.1), a))
		_oval(ci, paw, Vector2(rx * 0.14, ry * 0.15), Color(Loaf.DARK.lightened(0.1), a))
		ci.draw_arc(paw, ry * 0.145, 0.0, TAU, 20, Color(1, 1, 1, 0.28 * a), 1.3, true)     # a rim: it reads on the dark


static func _oval(ci: CanvasItem, c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 18:
		var t := TAU * i / 18.0
		pts.append(c + Vector2(cos(t) * r.x, sin(t) * r.y))
	ci.draw_colored_polygon(pts, col)


## A tiny raccoon head for a label or a row (`r` its half width, about 9 px): all one colour, with
## the dark mask and two eyes.
static func head(ci: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	var dark := Color(0.1, 0.08, 0.1, col.a)
	for s in [-1.0, 1.0]:
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(s * r * 0.2, -r * 0.6), p + Vector2(s * r * 0.78, -r * 1.1), p + Vector2(s * r * 0.92, -r * 0.2)]), col)
	Gfx.ellipse(ci, p, Vector2(r, r * 0.82), col, 20)
	for s in [-1.0, 1.0]:
		Gfx.ellipse(ci, p + Vector2(s * r * 0.44, -r * 0.08), Vector2(r * 0.46, r * 0.32), dark, 14)
		ci.draw_circle(p + Vector2(s * r * 0.44, -r * 0.1), r * 0.17, Color(1, 1, 1, col.a))
	Gfx.ellipse(ci, p + Vector2(0, r * 0.3), Vector2(r * 0.16, r * 0.11), dark, 10)
