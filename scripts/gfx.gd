class_name Gfx
extends RefCounted
## Shared look: palette, fonts and small drawing helpers.

const BG := Color(0.043, 0.051, 0.078)
const PANEL := Color(0.07, 0.08, 0.115, 0.94)
const PANEL_EDGE := Color(0.25, 0.29, 0.4)
const TEXT := Color(0.92, 0.94, 1.0)
const TEXT_DIM := Color(0.6, 0.64, 0.74)
const GOLD := Color(1.0, 0.8, 0.25)
const DANGER := Color(1.0, 0.27, 0.3)
const GOOD := Color(0.35, 0.95, 0.55)
const PLAYER := {"A": Color(0.33, 0.66, 1.0), "B": Color(1.0, 0.58, 0.22)}
const GHOST_TINT := Color(0.75, 0.95, 1.0)

static var _bold: FontVariation
static var _regular: Font


static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.9
	return _bold


static func font() -> Font:
	if _regular == null:
		_regular = ThemeDB.fallback_font
	return _regular


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


static func ellipse(ci: CanvasItem, c: Vector2, r: Vector2, col: Color, n := 20) -> void:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	ci.draw_colored_polygon(pts, col)


## Rounded rectangle (filled, optional border).
static func rrect(ci: CanvasItem, r: Rect2, col: Color, radius := 8.0, border := Color(0, 0, 0, 0), bw := 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(radius))
	sb.anti_aliasing = true
	if bw > 0.0:
		sb.border_color = border
		sb.set_border_width_all(int(bw))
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
static func key_hint(ci: CanvasItem, left: Vector2, key: String, caption: String, size := 13) -> float:
	var f := bold()
	var kw := maxf(text_w(f, key, size) + 12.0, 22.0)
	var r := Rect2(left + Vector2(0, -size * 0.85), Vector2(kw, size + 9))
	rrect(ci, Rect2(r.position + Vector2(0, 2), r.size), Color(0, 0, 0, 0.5), 5)
	rrect(ci, r, Color(0.86, 0.88, 0.95), 5)
	text_c(ci, f, r.get_center(), key, size, Color(0.1, 0.11, 0.16))
	ci.draw_string(font(), left + Vector2(kw + 7, size * 0.45), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size, TEXT_DIM)
	return kw + 14.0 + text_w(font(), caption, size)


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
