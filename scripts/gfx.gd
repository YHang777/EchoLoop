class_name Gfx
extends RefCounted
## Shared look: a restrained palette (near-black panels, one amber accent), clean
## sans-serif type and small drawing helpers.

const BG := Color(0.035, 0.038, 0.045)
const PANEL := Color(0.045, 0.05, 0.06, 0.86)
const PANEL_EDGE := Color(1, 1, 1, 0.09)
const TEXT := Color(0.93, 0.94, 0.95)
const TEXT_DIM := Color(0.62, 0.65, 0.7)
const GOLD := Color(0.96, 0.74, 0.32)      # accent: amber
# Team / danger / good colours are variables: the colour-blind palette (settings.gd)
# swaps them on this PC only. Render-only: the simulation never reads them.
static var DANGER := Color(0.94, 0.3, 0.3)
static var GOOD := Color(0.38, 0.86, 0.6)
static var PLAYER := {"A": Color(0.36, 0.64, 0.95), "B": Color(0.95, 0.6, 0.3),
	"C": Color(0.35, 0.85, 0.55), "D": Color(0.92, 0.42, 0.75)}
static var CONE_CALM := Color(1, 0.85, 0.3)      # guard / camera vision cone: calm .. alert
static var CONE_ALERT := Color(1, 0.15, 0.1)
static var calm_fx := false                      # "Reduce flashing": alarm / police lights pulse slowly
const SEATS := ["A", "B", "C", "D"]          # seat 0 = host
## Colour-blind friendly marker per player: A circle, B triangle, C square, D diamond.
const SHAPE := {"A": "circle", "B": "triangle", "C": "square", "D": "diamond"}
const GHOST_TINT := Color(0.62, 0.9, 1.0)

static var _bold: Font
static var _regular: Font
static var _heading: Font
static var _boxes := {}


## Clean sans-serif UI fonts from the OS (no bundled files); Godot's default font if missing.
static func _sys(names: Array, weight: int) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.fallbacks = [ThemeDB.fallback_font]
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	return f


static func bold() -> Font:
	if _bold == null:
		_bold = _sys(["Segoe UI Semibold", "Segoe UI", "Inter", "Helvetica Neue", "Arial"], 600)
	return _bold


static func font() -> Font:
	if _regular == null:
		_regular = _sys(["Segoe UI", "Inter", "Helvetica Neue", "Arial"], 400)
	return _regular


## Condensed display face for titles and big numbers.
static func heading() -> Font:
	if _heading == null:
		_heading = _sys(["Bahnschrift", "DIN Alternate", "Roboto Condensed", "Segoe UI Semibold", "Arial"], 600)
	return _heading


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


static func ellipse(ci: CanvasItem, c: Vector2, r: Vector2, col: Color, n := 20) -> void:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	ci.draw_colored_polygon(pts, col)


## Rounded rectangle (filled, optional border). Style boxes are cached: building a
## new StyleBoxFlat per call was a measurable part of the HUD's frame time.
static func rrect(ci: CanvasItem, r: Rect2, col: Color, radius := 4.0, border := Color(0, 0, 0, 0), bw := 0.0) -> void:
	var key := [col, int(radius), border, int(bw)]
	var sb: StyleBoxFlat = _boxes.get(key)
	if sb == null:
		if _boxes.size() > 512:
			_boxes.clear()
		sb = StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(int(radius))
		sb.anti_aliasing = true
		if bw > 0.0:
			sb.border_color = border
			sb.set_border_width_all(int(bw))
		_boxes[key] = sb
	ci.draw_style_box(sb, r)


## Text centred on a point.
static func text_c(ci: CanvasItem, f: Font, center: Vector2, s: String, size: int, col: Color) -> void:
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_string(f, center + Vector2(-w / 2.0, size * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


static func text_w(f: Font, s: String, size: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Pill label centred on a point. Returns its rect.
static func pill(ci: CanvasItem, center: Vector2, s: String, size: int, bg: Color, fg: Color, pad := 7.0) -> Rect2:
	var f := bold()
	var w := text_w(f, s, size) + pad * 2.0
	var hgt := size + pad * 0.9
	var r := Rect2(center - Vector2(w, hgt) / 2.0, Vector2(w, hgt))
	rrect(ci, r, bg, hgt / 2.0)
	text_c(ci, f, center, s, size, fg)
	return r


## Keyboard key chip + caption, drawn from a left point. Returns the width used.
static func key_hint(ci: CanvasItem, left: Vector2, key: String, caption: String, size := 13, alpha := 1.0) -> float:
	var f := bold()
	var kw := maxf(text_w(f, key, size) + 10.0, 20.0)
	var r := Rect2(left + Vector2(0, -size * 0.9), Vector2(kw, size + 7))
	rrect(ci, r, Color(1, 1, 1, 0.1 * alpha), 3, Color(1, 1, 1, 0.28 * alpha), 1)
	text_c(ci, f, r.get_center(), key, size - 1, Color(TEXT, alpha))
	ci.draw_string(font(), left + Vector2(kw + 6, size * 0.4), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(TEXT_DIM, alpha))
	return kw + 14.0 + text_w(font(), caption, size)


## A player's marker shape (see SHAPE) centred on c with "radius" r.
## Filled, or an outline of width `width` when width > 0.
static func player_shape(ci: CanvasItem, player: String, c: Vector2, r: float, col: Color, width := 0.0, rot := 0.0) -> void:
	var pts := PackedVector2Array()
	match SHAPE.get(player, "circle"):
		"triangle":
			for i in 3:
				pts.append(c + Vector2.from_angle(rot - PI / 2 + TAU * i / 3.0) * r * 1.2)
		"square":
			for i in 4:
				pts.append(c + Vector2.from_angle(rot + PI / 4 + TAU * i / 4.0) * r * 1.1)
		"diamond":
			for i in 4:
				pts.append(c + Vector2.from_angle(rot + TAU * i / 4.0) * Vector2(r * 1.25, r * 1.25) * Vector2(0.85 if i % 2 == 0 else 1.0, 1.0))
		_:
			if width > 0.0:
				ci.draw_arc(c, r, 0, TAU, 20, col, width)
			else:
				ci.draw_circle(c, r, col)
			return
	if width > 0.0:
		pts.append(pts[0])
		ci.draw_polyline(pts, col, width)
	else:
		ci.draw_colored_polygon(pts, col)


static func star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + TAU * i / 10.0
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	ci.draw_colored_polygon(pts, col)


static func draw_item(ci: CanvasItem, p: Vector2, kind: String, t: float) -> void:
	if kind == "coin":
		ci.draw_circle(p, 6, Color(0.85, 0.62, 0.1))
		ci.draw_circle(p, 4.5, GOLD)
		return
	if kind == "gold":
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-9, 5), p + Vector2(9, 5), p + Vector2(6, -4), p + Vector2(-6, -4)]), GOLD)
		ci.draw_line(p + Vector2(-6, -4), p + Vector2(6, -4), Color(1, 1, 0.8), 1.5)
		return
	if kind == "gem":
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, 8), p + Vector2(8, -2), p + Vector2(4, -7), p + Vector2(-4, -7), p + Vector2(-8, -2)]),
			Color(0.55, 0.9, 1.0))
		return
	if kind == "key":
		var g := GOLD
		ci.draw_circle(p + Vector2(-5, 0), 5.5, g.darkened(0.25))
		ci.draw_circle(p + Vector2(-5, 0), 2.2, Color(0.1, 0.08, 0.02))
		ci.draw_line(p + Vector2(0, 0), p + Vector2(10, 0), g, 3.0)
		ci.draw_line(p + Vector2(7, 0), p + Vector2(7, 4), g, 2.0)
		ci.draw_line(p + Vector2(10, 0), p + Vector2(10, 4), g, 2.0)
		ci.draw_circle(p + Vector2(-6.5, -1.5), 1.3, Color(1, 1, 0.8, 0.8))
	else:
		ellipse(ci, p + Vector2(0, 9), Vector2(9, 3), Color(0, 0, 0, 0.35))
		ci.draw_circle(p + Vector2(0, 2), 9, Color(0.78, 0.6, 0.18))
		ci.draw_circle(p + Vector2(0, 1), 8, Color(0.95, 0.76, 0.22))
		ci.draw_rect(Rect2(p + Vector2(-4, -9), Vector2(8, 4)), Color(0.7, 0.52, 0.14))
		text_c(ci, bold(), p + Vector2(0, 2), "$", 13, Color(0.35, 0.24, 0.02))
		var s := 0.5 + 0.5 * sin(t * 3.0 + p.x)
		star(ci, p + Vector2(7, -7), 2.0 + 2.5 * s, Color(1, 1, 0.85, 0.4 + 0.6 * s))
