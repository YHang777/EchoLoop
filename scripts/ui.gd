class_name Ui
extends RefCounted
## Take It Back's UI design system: one place for colour tokens, the type scale, spacing,
## radii, motion and the drawing primitives every screen is built from (panels with depth,
## cards that lift and glow, focus rings, keycaps + gamepad glyphs, tabs, stamps, meters,
## the blueprint backdrop). Everything is immediate-mode (CanvasItem draw calls) like the
## rest of the UI, and every style box / texture is built once and cached, so a screen
## costs a handful of draw commands, never allocations per frame.
##
## Render-only: nothing here is read by the simulation.

# ---------------------------------------------------------------- colour tokens
# Ink: the surfaces, from the backdrop up. A faint blue cast keeps the blacks rich, the
# amber brand colour (Gfx.GOLD, #F5BD52) is the one accent.
const INK_0 := Color(0.026, 0.030, 0.042)        # backdrop
const INK_1 := Color(0.050, 0.058, 0.078)        # panel
const INK_2 := Color(0.072, 0.082, 0.108)        # raised: cards, inputs
const INK_3 := Color(0.105, 0.118, 0.152)        # hover / keycap body
const LINE := Color(1, 1, 1, 0.075)              # hairlines
const LINE_HI := Color(1, 1, 1, 0.16)
const ACCENT := Color(0.96, 0.74, 0.32)          # = Gfx.GOLD (#F5BD52)
const ACCENT_HI := Color(1.0, 0.85, 0.55)
const ACCENT_INK := Color(0.11, 0.075, 0.02)     # text on an amber fill
const SCRIM := Color(0.012, 0.015, 0.022)

# ---------------------------------------------------------------- type scale (px on the 1152 x 648 canvas)
const T_DISPLAY := 64
const T_H1 := 32
const T_H2 := 22
const T_H3 := 16
const T_BODY := 13
const T_SMALL := 12
const T_EYEBROW := 11
const T_MIN := 11              # the smallest text anywhere (12 px at 1280 x 720)
## The smallest text now: T_MIN, or 12 on a phone's compact canvas (12 CSS px).
static func tmin() -> int:
	return 12 if compact else T_MIN

# ---------------------------------------------------------------- spacing + radii
const S1 := 4.0
const S2 := 8.0
const S3 := 12.0
const S4 := 16.0
const S5 := 24.0
const S6 := 32.0
const S7 := 48.0
const R_SM := 4.0
const R_MD := 8.0
const R_LG := 12.0

# ---------------------------------------------------------------- motion
const FAST := 0.15
const MED := 0.22
const SLOW := 0.4

static var _boxes := {}
static var _anims := {}
static var _polys := {}
static var _radial: GradientTexture2D
static var _grads := {}


# ================================================================ motion helpers

static func ease_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


static func ease_out_back(x: float, s := 1.7) -> float:
	x = clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + x * x * ((s + 1.0) * x + s)


## 0..1 over `dur` seconds after `t0` (+ delay), eased out.
static func appear(t0: float, delay := 0.0, dur := MED) -> float:
	return ease_out((Gfx.now() - t0 - delay) / maxf(dur, 0.001))


## A value that glides towards `target` (exponential smoothing on real time). One per key:
## use it for hover lift, focus glow and the sliding tab underline. Cheap (a dictionary).
static func glide(key, target: float, rate := 16.0) -> float:
	var now := Gfx.now()
	var s = _anims.get(key)
	if s == null:
		_anims[key] = [target, now]
		return target
	var dt := clampf(now - float(s[1]), 0.0, 0.1)
	var v: float = lerpf(float(s[0]), target, 1.0 - exp(-rate * dt))
	if absf(v - target) < 0.001:
		v = target
	s[0] = v
	s[1] = now
	return v


## A number that counts up from 0 to `value` over `dur` seconds after `since` = 0.
static func count(value: int, since: float, dur := 0.9, delay := 0.15) -> int:
	return roundi(value * ease_out((since - delay) / dur))


## Settings > Accessibility > Reduce motion: no squash, bounce, shake, flying chips or
## drifting shimmer; things fade instead. (Reduce flashing is Gfx.calm_fx.)
static var calm_motion := false


## A squash-and-stretch "boing" for `since` seconds after an event: 0 -> ~1 -> a small
## rebound -> 0 over `dur`. Scale things by 1 + amount * bump(...). 0 under Reduce motion.
static func bump(since: float, dur := 0.32) -> float:
	if calm_motion or since < 0.0 or since > dur:
		return 0.0
	var x := since / dur
	return sin(x * PI * 1.5) * (1.0 - x) * 1.25


static var _sel_at := {}


## The bump of a row / button that just became selected (hover, arrow keys, the stick):
## 0 when it isn't selected or settled. One timer per key.
static func sel_bump(key, sel: bool, dur := 0.26) -> float:
	if not sel:
		_sel_at.erase(key)
		return 0.0
	if not _sel_at.has(key):
		_sel_at[key] = Gfx.now()
		if _sel_at.size() > 400:
			_sel_at.clear()
	return bump(Gfx.now() - float(_sel_at.get(key, 0.0)), dur)


## A press squish (confirm on a menu row): ~0.94 at the press, springing back to 1.
static func press_k(since: float) -> float:
	if calm_motion or since < 0.0 or since > 0.22:
		return 1.0
	var x := since / 0.22
	return 1.0 - 0.07 * sin(x * PI) * (1.0 - x * 0.5)


## When a menu confirm was last pressed (Enter / A / a click; set by the HUD): the focused card's squish.
static var pressed_at := -10.0


## A menu button's scale: a little hop when it becomes selected (hover, keys, the stick) and a
## squish when it is pressed (`press_since` s ago, only while selected). 1.0 at rest and always
## under Reduce motion.
static func hover_press(key, sel: bool, press_since: float, amount := 0.08) -> float:
	var s := 1.0 + amount * sel_bump(key, sel)
	return s * (press_k(press_since) if sel else 1.0)


## Draw with a scale `s` about the point `c` (pair with ci.draw_set_transform(base)).
## Returns false (and sets nothing) when there is nothing to do: at rest, no transform
## command goes in (each one can split the browser's 2D batches). Pair with unscale().
static func scale_at(ci: CanvasItem, c: Vector2, s: float, base := Vector2.ZERO) -> bool:
	if absf(s - 1.0) < 0.0005 and base == Vector2.ZERO:
		return false
	ci.draw_set_transform(base + c - c * s, 0.0, Vector2(s, s))
	return true


static func unscale(ci: CanvasItem, did: bool, base := Vector2.ZERO) -> void:
	if did:
		ci.draw_set_transform(base)


## Draw rotated by `rot` (radians) and scaled by `s` about `c` (pair with unscale). False at rest.
static func tilt_at(ci: CanvasItem, c: Vector2, rot: float, s := 1.0, base := Vector2.ZERO) -> bool:
	if absf(rot) < 0.0005 and absf(s - 1.0) < 0.0005:
		return false
	ci.draw_set_transform(base + c - (c * s).rotated(rot), rot, Vector2(s, s))
	return true


## A room code printed like a ticket stub: a warm stub on the left (perforated, notched, an
## echo mark and "ADMIT CREW"), the code on the body. `since` = seconds since the code came up
## (it slides out of its slot). The lite UI gets the plain dark box (no extra draws).
static func ticket(ci: CanvasItem, r: Rect2, code: String, fs: int, a := 1.0, since := 10.0, notch_col := INK_1) -> void:
	var k := 1.0 if calm_motion else ease_out_back(clampf(since / 0.4, 0.0, 1.0), 1.6)
	r.position.y += (1.0 - k) * -10.0
	var ka := clampf(since / 0.15, 0.0, 1.0) * a
	if lite:
		rrect(ci, r, Color(0, 0, 0, 0.42 * ka), R_MD, Color(Gfx.GOLD, 0.35 * ka), 1)
		Ui.display_c(ci, r.get_center(), code, fs, Color(Gfx.GOLD, ka))
		return
	var stub := minf(r.size.x * 0.24, 120.0)
	var px := r.position.x + stub
	rrect(ci, r, Color(0.085, 0.072, 0.05, 0.96 * ka), R_MD, Color(Gfx.GOLD, 0.45 * ka), 1)
	rrect(ci, Rect2(r.position, Vector2(stub, r.size.y)), Color(Gfx.GOLD, 0.1 * ka), R_MD)
	var d := r.position.y + 10.0
	while d < r.end.y - 10.0:      # the perforation
		ci.draw_rect(Rect2(px - 0.75, d, 1.5, 4.0), Color(Gfx.GOLD, 0.4 * ka))
		d += 8.0
	ci.draw_circle(Vector2(px, r.position.y), 8.0, Color(notch_col, ka))     # notches bitten out of both edges
	ci.draw_circle(Vector2(px, r.end.y), 8.0, Color(notch_col, ka))
	var sc := Vector2(r.position.x + stub / 2.0, r.get_center().y)
	echo_glyph(ci, sc + Vector2(0, -9), 18, Color(Gfx.GOLD, 0.85 * ka))
	Gfx.text_c(ci, Gfx.caps(), sc + Vector2(0, 16), "ADMIT CREW", 9, Color(Gfx.GOLD, 0.75 * ka))
	Ui.display_c(ci, Vector2((px + r.end.x) / 2.0, r.get_center().y), code, fs, Color(Gfx.GOLD.lerp(Color(1, 0.95, 0.82),
		clampf(1.0 - (since - 0.2) / 0.5, 0.0, 1.0) if since > 0.2 else 0.0), ka))


## A soft four-point twinkle (the loot language, ART_BIBLE §9): one polygon.
static func sparkle(ci: CanvasItem, c: Vector2, r: float, col: Color, rot := 0.0) -> void:
	if r < 0.3 or col.a <= 0.01:
		return
	var pts := PackedVector2Array()
	for i in 8:
		var a := rot + TAU * i / 8.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.22))
	ci.draw_colored_polygon(pts, col)


## A coloured glow hugging all four screen edges (alarms, the spotted pulse): four gradient
## strips of one cached texture, so they batch. `th` = thickness as a share of the height.
static func edge_glow(ci: CanvasItem, r: Rect2, col: Color, th := 0.16, sides := Color(1, 1, 1, 1)) -> void:
	if col.a <= 0.004:
		return
	var t := r.size.y * th
	vfade(ci, Rect2(r.position, Vector2(r.size.x, t)), Color(col, col.a * sides.r))
	vfade(ci, Rect2(r.position.x, r.end.y - t, r.size.x, t), Color(col, col.a * sides.g), true)
	hfade(ci, Rect2(r.position, Vector2(t, r.size.y)), Color(col, col.a * sides.b))
	hfade(ci, Rect2(r.end.x - t, r.position.y, t, r.size.y), Color(col, col.a * sides.a), true)


# ================================================================ style boxes

## A cached StyleBoxFlat. `shadow` paints a soft blur of `ss` px around (and under) the box.
static func box(col: Color, radius := R_MD, border := Color(0, 0, 0, 0), bw := 0.0, shadow := Color(0, 0, 0, 0),
		ss := 0.0, soff := Vector2.ZERO, center := true) -> StyleBoxFlat:
	var key := [col, int(radius), border, int(bw * 2), shadow, int(ss), soff, center]
	var sb: StyleBoxFlat = _boxes.get(key)
	if sb == null:
		if _boxes.size() > 600:
			_boxes.clear()
		sb = StyleBoxFlat.new()
		sb.bg_color = col
		sb.draw_center = center
		sb.set_corner_radius_all(int(radius))
		sb.corner_detail = 6
		sb.anti_aliasing = not lite
		sb.anti_aliasing_size = 0.8
		if bw > 0.0:
			sb.border_color = border
			sb.set_border_width_all(int(ceilf(bw)))
		if ss > 0.0:
			sb.shadow_color = shadow
			sb.shadow_size = int(ss)
			sb.shadow_offset = soff
		_boxes[key] = sb
	return sb


## A soft drop shadow under a rect (draw it before the rect).
## The browser build on a built-in GPU skips soft shadows / glows and box anti-aliasing: every
## one was its own draw in the Compatibility renderer (Chrome's Direct3D path made each slow).
static var lite := false
## A phone (Touch.on): the UI canvas is the screen's own small size (Touch.compact_size), so
## text and buttons come out readable; screens lay out to Hud.W / Hud.H instead of 1152 x 648.
static var compact := false


static func shadow(ci: CanvasItem, r: Rect2, radius := R_LG, size := 22.0, alpha := 0.45, off := Vector2(0, 8)) -> void:
	if alpha <= 0.004 or lite:
		return
	ci.draw_style_box(box(Color(0, 0, 0, 0), radius, Color(0, 0, 0, 0), 0, Color(0, 0, 0, alpha), size, off, false), r)


## A coloured glow around a rect (focus, selected cards, the logo).
static func glow(ci: CanvasItem, r: Rect2, radius: float, col: Color, size := 16.0) -> void:
	if col.a <= 0.004 or lite:
		return
	ci.draw_style_box(box(Color(0, 0, 0, 0), radius, Color(0, 0, 0, 0), 0, col, size, Vector2.ZERO, false), r)


static func rrect(ci: CanvasItem, r: Rect2, col: Color, radius := R_MD, border := Color(0, 0, 0, 0), bw := 0.0) -> void:
	if Gfx.audit != null:
		Gfx.audit_plate(ci, r, col)
	ci.draw_style_box(box(col, radius, border, bw), r)


# ================================================================ gradients

static func _grad(stops: PackedFloat32Array, cols: PackedColorArray) -> Gradient:
	var g := Gradient.new()
	g.offsets = stops
	g.colors = cols
	return g


## White in the middle fading to clear at the edge (tint it with modulate).
static func radial_tex() -> Texture2D:
	if _radial == null:
		_radial = GradientTexture2D.new()
		_radial.width = 128
		_radial.height = 128
		_radial.fill = GradientTexture2D.FILL_RADIAL
		_radial.fill_from = Vector2(0.5, 0.5)
		_radial.fill_to = Vector2(1.0, 0.5)
		_radial.gradient = _grad(PackedFloat32Array([0.0, 0.45, 1.0]),
			PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)]))
	return _radial


## A linear white-to-clear gradient texture: "down" (white at the top), "up", "right"
## (white at the left) or "left". Built once.
static func grad_tex(dir: String) -> Texture2D:
	var t: GradientTexture2D = _grads.get(dir)
	if t == null:
		t = GradientTexture2D.new()
		var vert := dir in ["down", "up"]
		t.width = 4 if vert else 64
		t.height = 64 if vert else 4
		t.fill_from = {"down": Vector2(0, 0), "up": Vector2(0, 1), "right": Vector2(0, 0), "left": Vector2(1, 0)}[dir]
		t.fill_to = {"down": Vector2(0, 1), "up": Vector2(0, 0), "right": Vector2(1, 0), "left": Vector2(0, 0)}[dir]
		t.gradient = _grad(PackedFloat32Array([0.0, 1.0]), PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)]))
		_grads[dir] = t
	return t


## A soft round light (radial gradient) centred on c.
static func light(ci: CanvasItem, c: Vector2, radius: Vector2, col: Color) -> void:
	ci.draw_texture_rect(radial_tex(), Rect2(c - radius, radius * 2.0), false, col)


## A vertical fade: `col` at the top edge of r to clear at the bottom (flip: clear -> col).
static func vfade(ci: CanvasItem, r: Rect2, col: Color, flip := false) -> void:
	ci.draw_texture_rect(grad_tex("up" if flip else "down"), r, false, col)


## A horizontal fade: `col` at the left edge to clear at the right (flip: right to left).
static func hfade(ci: CanvasItem, r: Rect2, col: Color, flip := false) -> void:
	ci.draw_texture_rect(grad_tex("left" if flip else "right"), r, false, col)


## A hairline that is brightest in the middle and fades out at both ends.
static func rule(ci: CanvasItem, a: Vector2, w: float, col: Color, h := 1.0) -> void:
	hfade(ci, Rect2(a.x + w / 2.0, a.y, w / 2.0, h), col)
	hfade(ci, Rect2(a.x, a.y, w / 2.0, h), col, true)


## The outline of a rounded rect as points (cached by size), for gradient fills.
static func _rr_points(sz: Vector2, radius: float) -> PackedVector2Array:
	var key := [int(sz.x), int(sz.y), int(radius)]
	var pts: PackedVector2Array = _polys.get(key, PackedVector2Array())
	if pts.is_empty():
		if _polys.size() > 300:
			_polys.clear()
		radius = minf(radius, minf(sz.x, sz.y) / 2.0)
		var cs := [Vector2(sz.x - radius, radius), Vector2(sz.x - radius, sz.y - radius), Vector2(radius, sz.y - radius),
			Vector2(radius, radius)]
		for q in 4:
			for i in 6:
				var a := -PI / 2.0 + (q + i / 5.0) * PI / 2.0
				pts.append(cs[q] + Vector2.from_angle(a) * radius)
		_polys[key] = pts
	return pts


## A rounded rect filled with a vertical gradient (top -> bottom colour).
static func grad_rrect(ci: CanvasItem, r: Rect2, top: Color, bottom: Color, radius := R_MD) -> void:
	if Gfx.audit != null:
		Gfx.audit_plate(ci, r, top)
	var pts := _rr_points(r.size, radius)
	var out := PackedVector2Array()
	out.resize(pts.size())
	var cols := PackedColorArray()
	cols.resize(pts.size())
	for i in pts.size():
		out[i] = r.position + pts[i]
		cols[i] = top.lerp(bottom, pts[i].y / maxf(r.size.y, 1.0))
	ci.draw_polygon(out, cols)


# ================================================================ surfaces

## The standard surface: soft drop shadow, a slightly lit top (gradient), a hairline edge
## and a highlight along the top. `tone` 1 = panel, 2 = raised (cards); `accent` puts a
## glowing rule across the top edge.
static func panel(ci: CanvasItem, r: Rect2, tone := 1, alpha := 1.0, accent := Color(0, 0, 0, 0), radius := R_LG,
		lifted := true) -> void:
	if alpha <= 0.004:
		return
	if Gfx.audit != null:
		Gfx.audit_plate(ci, r, Color(0, 0, 0, alpha))
	var base := INK_1 if tone <= 1 else INK_2
	if lifted:
		shadow(ci, r, radius, 40.0, 0.34 * alpha, Vector2(0, 5))
	grad_rrect(ci, r, Color(base.lightened(0.07), 0.94 * alpha), Color(base.darkened(0.12), 0.96 * alpha), radius)
	ci.draw_style_box(box(Color(0, 0, 0, 0), radius, Color(LINE, LINE.a * alpha), 1.0), r)
	rule(ci, r.position + Vector2(radius, 1), r.size.x - radius * 2.0, Color(1, 1, 1, 0.07 * alpha))
	if not lite and r.size.x > 120.0 and r.size.y > 60.0:
		# printed card stock: a second hairline 4 px in, warm, barely there (skipped in the lite UI)
		ci.draw_style_box(box(Color(0, 0, 0, 0), maxf(radius - 4.0, 2.0), Color(1.0, 0.92, 0.75, 0.035 * alpha), 1.0), r.grow(-4.0))
	if accent.a > 0.0:
		rule(ci, r.position + Vector2(radius * 0.5, 0), r.size.x - radius, Color(accent, accent.a * alpha), 2.0)
		light(ci, Vector2(r.get_center().x, r.position.y), Vector2(minf(r.size.x * 0.45, 260.0), 40.0),
			Color(accent, 0.10 * alpha))


## A dossier folder tab on a panel's top edge, left: a short raised tab in the panel's own
## stock, its rim in the accent, carrying one small stripe per crew colour (`cols`: the seats
## at the table). Personality, not information: skipped in the lite UI (no extra draws there).
## Needs ~12 px clear above the panel. Draws: 2 + one per colour.
static func dossier_tab(ci: CanvasItem, r: Rect2, alpha := 1.0, cols: Array = [], accent := Color(0, 0, 0, 0),
		x_off := 22.0) -> void:
	if lite or alpha <= 0.004:
		return
	var n := cols.size()
	var w := maxf(54.0, 15.0 * n + 24.0)
	var x0 := r.position.x + x_off
	var y0 := r.position.y + 1.0
	var h := 11.0
	var rim := PackedVector2Array([Vector2(x0 - 7, y0), Vector2(x0 - 1, y0 - h + 2), Vector2(x0 + 2, y0 - h),
		Vector2(x0 + w - 2, y0 - h), Vector2(x0 + w + 1, y0 - h + 2), Vector2(x0 + w + 7, y0)])
	ci.draw_colored_polygon(rim, Color(INK_1.lightened(0.085).lerp(Color(1.0, 0.9, 0.75), 0.02), 0.96 * alpha))
	var edge: Color = Color(accent, 0.8 * alpha) if accent.a > 0.0 else Color(LINE, LINE.a * alpha)
	ci.draw_polyline(rim, edge, 1.5 if accent.a > 0.0 else 1.0, true)
	for i in n:
		rrect(ci, Rect2(x0 + (w - 15.0 * n + 3.0) / 2.0 + i * 15.0, y0 - h + 4.0, 12.0, 3.5), Color(cols[i], 0.95 * alpha), 1.75)


## A card that lifts and glows when focused. `k` 0..1 is the (glided) focus amount.
## Returns the rect as drawn (lifted).
static func card(ci: CanvasItem, r: Rect2, k: float, accent := ACCENT, alpha := 1.0, radius := R_LG, dim := false) -> Rect2:
	# focus lifts it 4 px; the moment it gains focus it hops a little higher and settles
	var hop := sel_bump(["card", int(r.position.x), int(r.position.y), int(r.size.x)], k > 0.5, 0.3)
	var lr := Rect2(r.position + Vector2(0, -4.0 * k - 3.0 * hop), r.size)
	if k > 0.5:      # confirmed (Enter / A / a click): the focused card squishes and springs back
		var pk := press_k(Gfx.now() - pressed_at)
		if pk < 1.0:
			lr = Rect2(lr.get_center() - lr.size * pk / 2.0, lr.size * pk)
	shadow(ci, lr, radius, 28.0 + 14.0 * k, (0.28 + 0.14 * k) * alpha, Vector2(0, 4 + 4 * k))
	if k > 0.01:
		glow(ci, lr, radius, Color(accent, 0.16 * k * alpha), 18.0)
	# a warm, lighter top (printed card stock under a desk lamp) fading to ink: same draws
	var top := INK_2.lerp(Color(0.33, 0.27, 0.2), 0.07).lightened(0.07 + 0.06 * k)
	var bot := INK_1
	if dim:
		top = INK_1.lightened(0.03)
	grad_rrect(ci, lr, Color(top, 0.97 * alpha), Color(bot, 0.97 * alpha), radius)
	if k > 0.01:
		light(ci, Vector2(lr.get_center().x, lr.position.y), Vector2(lr.size.x * 0.7, 70.0), Color(accent, 0.11 * k * alpha))
	ci.draw_style_box(box(Color(0, 0, 0, 0), radius, Color(LINE.lerp(Color(accent, 0.85), k), (0.08 + 0.75 * k) * alpha), 1.0), lr)
	rule(ci, lr.position + Vector2(radius, 1), lr.size.x - radius * 2.0, Color(1, 1, 1, (0.07 + 0.08 * k) * alpha))
	return lr


## Keyboard / gamepad focus on any rect: an amber hairline ring with a soft outer glow.
static func focus_ring(ci: CanvasItem, r: Rect2, radius := R_MD, k := 1.0, col := ACCENT) -> void:
	if k <= 0.01:
		return
	glow(ci, r, radius, Color(col, 0.22 * k), 12.0)
	ci.draw_style_box(box(Color(0, 0, 0, 0), radius, Color(col, 0.9 * k), 1.5), r.grow(1.0))


## The highlight of a selected list row: an amber wash fading to the right and a bar.
static func row_select(ci: CanvasItem, r: Rect2, k := 1.0, col := ACCENT) -> void:
	if k <= 0.01:
		return
	rrect(ci, r, Color(1, 1, 1, 0.035 * k), R_SM + 2)
	hfade(ci, Rect2(r.position, Vector2(minf(r.size.x, 360.0), r.size.y)), Color(col, 0.13 * k))
	# the selection bar springs to full height as the row is picked (a small, quick hop)
	var hop := sel_bump(["row", int(r.position.x), int(r.position.y), int(r.size.x)], k > 0.5, 0.28)
	var bh := r.size.y * (0.6 + 0.25 * hop)
	var bar := Rect2(r.position.x, r.get_center().y - bh / 2.0, 3, bh)
	glow(ci, bar, 1.5, Color(col, 0.45 * k), 6.0)
	rrect(ci, bar, Color(col, k), 1.5)


## A full-screen scrim for modals (and the bleed beyond the 16:9 design).
static func scrim(ci: CanvasItem, r: Rect2, a: float) -> void:
	ci.draw_rect(r, Color(SCRIM, 0.62 * a))
	vfade(ci, Rect2(r.position.x, r.end.y - r.size.y * 0.5, r.size.x, r.size.y * 0.5), Color(0, 0, 0, 0.35 * a), true)


## The menus' backdrop: deep ink, a warm key light from the top left, a cool fill from the
## bottom right, a faint blueprint grid and a vignette. `r` is the whole screen.
static func backdrop(ci: CanvasItem, r: Rect2, alpha := 1.0, grid := true) -> void:
	ci.draw_rect(r, Color(INK_0, alpha))
	light(ci, r.position + Vector2(r.size.x * 0.12, -r.size.y * 0.05), Vector2(r.size.x * 0.75, r.size.y * 0.9),
		Color(ACCENT, 0.075 * alpha))
	light(ci, r.end - Vector2(r.size.x * 0.1, r.size.y * 0.05), Vector2(r.size.x * 0.6, r.size.y * 0.8),
		Color(0.35, 0.55, 1.0, 0.05 * alpha))
	if grid:
		blueprint(ci, r, 0.022 * alpha)
	vfade(ci, Rect2(r.position.x, r.end.y - 140, r.size.x, 140), Color(0, 0, 0, 0.45 * alpha), true)


## A blueprint grid (minor every 24 px, major every 96 px).
static func blueprint(ci: CanvasItem, r: Rect2, a: float) -> void:
	var x := floorf(r.position.x / 24.0) * 24.0
	while x < r.end.x:
		var major := is_zero_approx(fmod(absf(x), 96.0))
		ci.draw_rect(Rect2(x, r.position.y, 1, r.size.y), Color(0.55, 0.75, 1.0, a * (2.0 if major else 1.0)))
		x += 24.0
	var y := floorf(r.position.y / 24.0) * 24.0
	while y < r.end.y:
		var major := is_zero_approx(fmod(absf(y), 96.0))
		ci.draw_rect(Rect2(r.position.x, y, r.size.x, 1), Color(0.55, 0.75, 1.0, a * (2.0 if major else 1.0)))
		y += 24.0


# ================================================================ type

## Small tracked capitals for labels ("CREW FUND").
## (Never smaller than T_MIN: 11 on the 1152 x 648 canvas is 12 px at 1280 x 720.)
static func eyebrow(ci: CanvasItem, p: Vector2, s: String, col := Gfx.TEXT_DIM, size := T_EYEBROW, w := -1.0) -> void:
	ci.draw_string(Gfx.caps(), p, s, HORIZONTAL_ALIGNMENT_LEFT, w, maxi(size, tmin()), col)


static func eyebrow_w(s: String, size := T_EYEBROW) -> float:
	return Gfx.text_w(Gfx.caps(), s, maxi(size, tmin()))


## An eyebrow with a 1 px dark shadow, for labels drawn straight over the 3D view.
static func eyebrow_over(ci: CanvasItem, p: Vector2, s: String, col := Gfx.TEXT_DIM, size := T_EYEBROW) -> void:
	eyebrow(ci, p + Vector2(0, 1), s, Color(0, 0, 0, 0.55 * col.a), size)
	eyebrow(ci, p, s, col, size)


## Big condensed display type, optionally with a soft shadow for legibility over 3D.
static func display(ci: CanvasItem, p: Vector2, s: String, size: int, col: Color, shadowed := false) -> void:
	if shadowed:
		ci.draw_string(Gfx.display(), p + Vector2(0, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.45 * col.a))
	ci.draw_string(Gfx.display(), p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


static func display_c(ci: CanvasItem, c: Vector2, s: String, size: int, col: Color) -> void:
	var w := Gfx.text_w(Gfx.display(), s, size)
	ci.draw_string(Gfx.display(), c + Vector2(-w / 2.0, size * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## A screen header: tracked eyebrow over a big display title. Returns the title's width.
static func header(ci: CanvasItem, p: Vector2, eyebrow_s: String, title: String, alpha := 1.0) -> float:
	eyebrow(ci, p, eyebrow_s, Color(ACCENT, 0.85 * alpha), T_EYEBROW)
	display(ci, p + Vector2(-1, 34), title, T_H1 + 4, Color(Gfx.TEXT, alpha))
	return Gfx.text_w(Gfx.display(), title, T_H1 + 4)


## A stat in a header: tracked label over a big number.
static func stat(ci: CanvasItem, right: float, y: float, label: String, value: String, col: Color) -> float:
	var w := maxf(Gfx.text_w(Gfx.display(), value, 26), eyebrow_w(label)) + 2.0
	var x := right - w
	eyebrow(ci, Vector2(x, y), label)
	display(ci, Vector2(x, y + 28), value, 26, col)
	return x


# ================================================================ badges, meters, chips

## A tinted pill badge (status, multipliers). Returns its rect.
static func badge(ci: CanvasItem, c: Vector2, s: String, col: Color, size := T_EYEBROW, pad := 8.0, alpha := 1.0) -> Rect2:
	size = maxi(size, tmin())
	var w := Gfx.text_w(Gfx.caps(), s, size) + pad * 2.0
	var h := size + 9.0
	var r := Rect2(c - Vector2(w, h) / 2.0, Vector2(w, h))
	rrect(ci, r, Color(col, 0.14 * alpha), h / 2.0, Color(col, 0.38 * alpha), 1.0)
	var tw := Gfx.text_w(Gfx.caps(), s, size)
	ci.draw_string(Gfx.caps(), Vector2(c.x - tw / 2.0, c.y + size * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col.lightened(0.12), alpha))
	return r


static func badge_w(s: String, size := T_EYEBROW, pad := 8.0) -> float:
	return Gfx.text_w(Gfx.caps(), s, maxi(size, tmin())) + pad * 2.0


## A rounded progress bar on a track.
static func meter(ci: CanvasItem, r: Rect2, frac: float, col: Color, track := Color(1, 1, 1, 0.08), glow_it := false) -> void:
	var rad := r.size.y / 2.0
	rrect(ci, r, track, rad)
	var w := r.size.x * clampf(frac, 0.0, 1.0)
	if w >= 1.0:
		var fr := Rect2(r.position, Vector2(maxf(w, r.size.y), r.size.y))
		if glow_it:
			glow(ci, fr, rad, Color(col, 0.35), 6.0)
		rrect(ci, fr, col, rad)


## Five Heat pips, amber through red: the one Heat style everywhere (12 x 6, radius 2; pass
## `scale` for a bigger set). Empty pips are an outlined track (>= 3:1 on any panel), and
## `ghost` marks pips that were lit before (a drop: hollow, outlined in GOOD).
static func heat_pips(ci: CanvasItem, p: Vector2, lv: int, scale := 1.0, ghost := 0) -> float:
	var w := 12.0 * scale
	var h := 6.0 * scale
	var gap := 3.0 * scale
	for i in 5:
		var r := Rect2(p + Vector2(i * (w + gap), 0), Vector2(w, h))
		if i < lv:
			rrect(ci, r, Gfx.GOLD.lerp(Gfx.DANGER, i / 4.0), 2.0 * scale)
		elif i < ghost:
			rrect(ci, r, Color(Gfx.GOOD, 0.18), 2.0 * scale, Color(Gfx.GOOD, 0.8), 1.0)
		else:
			rrect(ci, r, Color(1, 1, 1, 0.10), 2.0 * scale, Color(1, 1, 1, 0.34), 1.0)
	return 5 * (w + gap) - gap


static func heat_pips_w(scale := 1.0) -> float:
	return 5 * 15.0 * scale - 3.0 * scale


## Three stars (best result), filled amber up to `n`.
static func stars(ci: CanvasItem, p: Vector2, n: int, r := 6.0, gap := 16.0, alpha := 1.0) -> void:
	for s in 3:
		if s < n:
			Gfx.star(ci, p + Vector2(s * gap, 0), r, Color(Gfx.GOLD, alpha))
		else:
			star_outline(ci, p + Vector2(s * gap, 0), r, Color(Gfx.TEXT_DIM, 0.75 * alpha))


## An empty star: a 1.2 px outline (reads as "not yet", never as a smudge).
static func star_outline(ci: CanvasItem, c: Vector2, r: float, col: Color, w := 1.2) -> void:
	var pts := PackedVector2Array()
	for i in 11:
		var a := -PI / 2 + TAU * i / 10.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	ci.draw_polyline(pts, col, w, true)


## Difficulty insignia: 1-4 stacked chevrons in the tier colour.
static func tier_emblem(ci: CanvasItem, c: Vector2, tier: int, s: float, col: Color) -> void:
	var n := clampi(tier + 1, 1, 4)
	var step := s * 0.42
	var y0 := c.y - (n - 1) * step / 2.0
	for i in n:
		var y := y0 + i * step
		var pts := PackedVector2Array([c + Vector2(-s, 0), c + Vector2(0, -s * 0.55), c + Vector2(s, 0)])
		for j in pts.size():
			pts[j].y += y - c.y + s * 0.25
		ci.draw_polyline(pts, Color(col, 1.0 - i * 0.12), maxf(2.0, s * 0.22), true)


# ================================================================ keycaps + gamepad glyphs

const PAD_FACE := {"A": 0, "B": 1, "X": 2, "Y": 3, "×": 0, "○": 1, "□": 2, "△": 3}


## Face-button colours (Xbox letters, or the PlayStation shapes' colours).
static func pad_color(n: int, ps: bool) -> Color:
	if ps:
		return [Color(0.48, 0.64, 0.98), Color(0.95, 0.38, 0.42), Color(0.88, 0.5, 0.85), Color(0.32, 0.84, 0.74)][n]
	return [Color(0.42, 0.8, 0.34), Color(0.93, 0.33, 0.3), Color(0.32, 0.58, 0.98), Color(0.97, 0.8, 0.22)][n]


## A gamepad face button as a coloured disc with its letter / shape.
static func pad_button(ci: CanvasItem, c: Vector2, label: String, r: float, alpha := 1.0) -> void:
	var n: int = PAD_FACE.get(label, 0)
	var ps := label in ["×", "○", "□", "△"]
	var col := pad_color(n, ps)
	ci.draw_circle(c + Vector2(0, 1.2), r, Color(0, 0, 0, 0.35 * alpha))
	ci.draw_circle(c, r, Color(col.darkened(0.55), 0.95 * alpha))
	ci.draw_arc(c, r - 0.6, 0, TAU, 24, Color(col, 0.95 * alpha), 1.4, true)
	Gfx.text_c(ci, Gfx.bold(), c + Vector2(0, -0.5), label, int(r * 1.15), Color(col.lightened(0.35), alpha))


## A keycap (keyboard key, or a gamepad button when the label is one) with its left edge
## at `left` and its text on the baseline `left.y`. Returns its width.
static func keycap(ci: CanvasItem, left: Vector2, key: String, size := 12, alpha := 1.0, edge := Color(1, 1, 1, 0.16)) -> float:
	var h := size + 9.0
	var top := left.y - size * 0.92 - 1.0
	if GameSettings.inst().using_pad and PAD_FACE.has(key):
		var rr := h / 2.0
		pad_button(ci, Vector2(left.x + rr, top + rr), key, rr, alpha)
		return h
	var kw := keycap_w(key, size)
	var r := Rect2(left.x, top, kw, h)
	# body with a darker lip under it: reads as a physical key
	rrect(ci, Rect2(r.position + Vector2(0, 2), r.size), Color(0, 0, 0, 0.5 * alpha), 5)
	grad_rrect(ci, r, Color(INK_3.lightened(0.12), 0.98 * alpha), Color(INK_3, 0.98 * alpha), 5)
	ci.draw_style_box(box(Color(0, 0, 0, 0), 5, Color(edge, edge.a * alpha), 1.0), r)
	_cap_face(ci, r, key, maxi(size - 1, T_MIN), Color(Gfx.TEXT, alpha))
	return kw


## A keycap centred vertically on `cy` (beside a label of another size). Returns its width.
static func keycap_c(ci: CanvasItem, left_x: float, cy: float, key: String, size := 12, alpha := 1.0) -> float:
	return keycap(ci, Vector2(left_x, cy + size * 0.92 + 1.0 - (size + 9.0) / 2.0), key, size, alpha)


const ARROWS := {"↑": -PI / 2, "↓": PI / 2, "←": PI, "→": 0.0}


## The width of a keycap (keyboard key or the drawn gamepad glyphs).
static func keycap_w(key: String, size := 12) -> float:
	var h := size + 9.0
	if GameSettings.inst().using_pad and PAD_FACE.has(key):
		return h
	var g := _glyph_kind(key)
	if g == "dpad" or g == "stick":
		return h
	if g == "arrows":
		return maxf(h, key.length() * (size * 0.62) + 10.0)
	return maxf(Gfx.text_w(Gfx.bold(), key, maxi(size - 1, T_MIN)) + 12.0, h)


## Keys drawn as vector glyphs (never a fallback-font arrow): the D-pad, the sticks, arrows.
static func _glyph_kind(key: String) -> String:
	if key.begins_with("D-PAD"):
		return "dpad"
	if key in ["L-STICK", "R-STICK", "L STICK", "R STICK", "LS", "RS", "L3", "R3"]:
		return "stick"
	if key != "" and Array(key.split("")).all(func(c: String) -> bool: return ARROWS.has(c)):
		return "arrows"
	return ""


static func _cap_face(ci: CanvasItem, r: Rect2, key: String, fs: int, col: Color) -> void:
	match _glyph_kind(key):
		"dpad":
			var c := Vector2(r.position.x + r.size.y / 2.0, r.get_center().y)
			var u := r.size.y * 0.19
			var lit: Array = []
			for ch in ARROWS:
				if key.contains(ch):
					lit.append(ch)
			if lit.is_empty():
				lit = ARROWS.keys()
			for ch in ARROWS:
				var d := Vector2.from_angle(float(ARROWS[ch]))
				var arm := Rect2(c + d * u * 1.05 - Vector2(u, u) * 0.5, Vector2(u, u))
				rrect(ci, arm.grow(u * 0.08), Color(col, 0.95 if ch in lit else 0.28), 1.5)
			rrect(ci, Rect2(c - Vector2(u, u) * 0.5, Vector2(u, u)), Color(col, 0.28), 1)
		"stick":
			var c := Vector2(r.position.x + r.size.y / 2.0, r.get_center().y)
			ci.draw_arc(c, r.size.y * 0.33, 0, TAU, 20, col, 1.4, true)
			Gfx.text_c(ci, Gfx.bold(), c + Vector2(0, -0.5), key.left(1), maxi(fs - 2, 9), col)
		"arrows":
			var n := key.length()
			var step := (r.size.x - 10.0) / n
			for i in n:
				var c := Vector2(r.position.x + 5.0 + step * (i + 0.5), r.get_center().y)
				arrow_head(ci, c, float(ARROWS[key[i]]), fs * 0.36, col)
		_:
			Gfx.text_c(ci, Gfx.bold(), r.get_center() + Vector2(0, -0.5), key, fs, col)


## A small filled triangle pointing along `ang` (keycap arrows, list "more" markers).
static func arrow_head(ci: CanvasItem, c: Vector2, ang: float, s: float, col: Color) -> void:
	var d := Vector2.from_angle(ang)
	var o := d.orthogonal()
	ci.draw_colored_polygon(PackedVector2Array([c + d * s, c - d * s * 0.7 + o * s * 0.85, c - d * s * 0.7 - o * s * 0.85]), col)


## Free text that names a key ("hold E", "press E", "press Enter to rewind") written for the
## default keyboard: the key follows the player's bindings and the last device used (the pad
## button after a gamepad input). Display only; cheap enough to call per redraw of a menu.
static func prompt(s: String) -> String:
	if s.find(" E") < 0 and s.find("Enter") < 0:
		return s
	if _prompt_re == null:
		_prompt_re = RegEx.create_from_string("\\b([Hh]old|[Pp]ress) E\\b")
	var gs := GameSettings.inst()
	s = _prompt_re.sub(s, "$1 " + gs.hint("p1_use"), true)
	s = s.replace("press Enter to rewind", "press %s to rewind" % gs.hint("p1_done"))
	if Touch.on and Touch.last:      # a phone: "Tap USE to open", "tap DONE to rewind", "tap to go on"
		s = s.replace("Press Enter to start the loop", "Tap Start to begin the loop").replace("Press Enter to start", "Tap Start") \
			.replace("Press Enter", "Tap the screen")      # (the briefing's go is its Start button)
		s = s.replace("Press " + gs.hint("p1_use"), "Tap " + gs.hint("p1_use")).replace("press ", "tap ")
		return s.replace("tap Enter", "tap the screen")
	return s.replace("press Enter", "press " + gs.menu_glyph("ENTER"))


static var _prompt_re: RegEx


## Sentence case for captions and descriptions: the first letter capitalised, the rest kept.
static func cap(s: String) -> String:
	for i in s.length():
		var ch := s[i]
		if ch.to_upper() != ch.to_lower():
			return s.substr(0, i) + ch.to_upper() + s.substr(i + 1)
	return s


## `danger`: a destructive action (the keycap edge and caption in DANGER).
static func key_hint(ci: CanvasItem, left: Vector2, key: String, caption: String, size := 13, alpha := 1.0, danger := false) -> float:
	caption = cap(caption)
	key = GameSettings.inst().menu_glyph(key)     # keyboard menu keys -> gamepad buttons
	if _bare(key) and caption != "":      # a phone: a key the screen hasn't got: the words only
		ci.draw_string(Gfx.font(), left + Vector2(0, size * 0.36 - 1.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
			Color(Gfx.DANGER.lightened(0.25) if danger else Gfx.TEXT_DIM.lightened(0.1), alpha))
		return Gfx.text_w(Gfx.font(), caption, size)
	var kw := keycap(ci, left, key, size, alpha, Color(Gfx.DANGER, 0.7) if danger else Color(1, 1, 1, 0.16))
	if caption == "":
		return kw
	var cc := Gfx.DANGER.lightened(0.25) if danger else Gfx.TEXT_DIM.lightened(0.1)
	ci.draw_string(Gfx.font(), left + Vector2(kw + 7, size * 0.36 - 1.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(cc, alpha))
	return kw + 15.0 + Gfx.text_w(Gfx.font(), caption, size)


static func key_hint_w(key: String, caption: String, size := 13) -> float:
	caption = cap(caption)
	key = GameSettings.inst().menu_glyph(key)
	if _bare(key) and caption != "":
		return Gfx.text_w(Gfx.font(), caption, size)
	return keycap_w(key, size) + (15.0 + Gfx.text_w(Gfx.font(), caption, size) if caption != "" else 0.0)


## Touch is the last input and `key` is a keyboard key (not an on-screen button's name).
static func _bare(key: String) -> bool:
	return Touch.on and Touch.last and not (key in Touch.LABELS.values() or key in ["STICK", "DRAG", "TOUCH", "TAP"])


## A row of key hints centred in [x, x + width] on the baseline y. Returns each hint's
## clickable rect: [[Rect2, key], ...] (mouse support for footers). `danger` = the index of
## a destructive action.
## Key hints that mean nothing on a touch screen (tapping the item does the same): hidden
## from hint rows and footers while touch is the last input (scripts/touch.gd).
const TOUCH_HIDDEN_KEYS := ["W / S", "A / D", "Q / E", "W A S D", "[ ]", "0-9", "CTRL+V", "TAB_PREV", "TAB_NEXT"]


static func hint_row(ci: CanvasItem, x: float, y: float, width: float, keys: Array, size := 12, gap := 22.0, alpha := 1.0,
		danger := -1) -> Array:
	if Touch.on and Touch.last:      # a phone: no keyboard-only hints (arrows, letter pairs, paste)
		var kept: Array = []
		var nd := -1
		for i in keys.size():
			# (the corner "‹ Back" button is up: no second Back / Close in the footer)
			var dup: bool = TouchBack.showing and String(keys[i][0]) == "ESC" and String(keys[i][1]).to_lower() in ["back", "close"]
			if not String(keys[i][0]) in TOUCH_HIDDEN_KEYS and not dup:
				if i == danger:
					nd = kept.size()
				kept.append(keys[i])
		keys = kept
		danger = nd
		return _pill_row(ci, x, y, width, keys, alpha, danger)
	var total := -gap
	for k in keys:
		total += key_hint_w(k[0], k[1], size) + gap
	var px := x + (width - total) / 2.0
	var hits: Array = []
	for i in keys.size():
		var k: Array = keys[i]
		var w := key_hint(ci, Vector2(px, y), k[0], k[1], size, alpha, i == danger)
		hits.append([Rect2(px - 6, y - size - 8, w + 12, size + 16), k[0]])
		px += w + gap
	return hits


## A phone's hint row: each action a caption-only button (no key glyph), centred on the
## row's baseline, 32 px tall with a 44 px tap area. Returns [rect, key] hits like hint_row.
static func _pill_row(ci: CanvasItem, x: float, y: float, width: float, keys: Array, alpha: float, danger: int) -> Array:
	var fs := 13
	var gap := 10.0
	var total := -gap
	for k in keys:
		total += Gfx.text_w(Gfx.bold(), cap(String(k[1])), fs) + 28.0 + gap
	var px := x + (width - total) / 2.0
	var hits: Array = []
	for i in keys.size():
		var k: Array = keys[i]
		var label := cap(String(k[1]))
		var w := Gfx.text_w(Gfx.bold(), label, fs) + 28.0
		var r := Rect2(px, y - 20, w, 32)
		var col := Gfx.DANGER if i == danger else Gfx.TEXT
		rrect(ci, r, Color(INK_2, 0.92 * alpha), 10, Color(col, 0.28 * alpha), 1)
		Gfx.text_c(ci, Gfx.bold(), r.get_center(), label, fs, Color(col, alpha))
		hits.append([Rect2(px - gap / 2.0, r.get_center().y - 22, w + gap, 44), k[0]])
		px += w + gap
	return hits


## The key a hint's name stands for ("ESC" -> KEY_ESCAPE, "R" -> KEY_R), -1 for the
## hints that are no single key (pairs, ranges).
static func hint_keycode(k: String) -> int:
	match k:
		"ENTER": return KEY_ENTER
		"ESC": return KEY_ESCAPE
		"BACKSPACE": return KEY_BACKSPACE
		"TAB": return KEY_TAB
		"W / S", "A / D", "Q / E", "W A S D", "[ ]", "0-9": return -1
	return OS.find_keycode_from_string(k) if k.length() == 1 else -1


## The key of the hint (a footer pill on a phone, a keycap on a PC) under p, -1 if none:
## `hits` as hint_row / footer return them. A tap on "Back" is the Esc the screen handles.
static func hint_key_at(hits: Array, p: Vector2) -> int:
	for h in hits:
		if (h[0] as Rect2).has_point(p):
			return hint_keycode(String(h[1]))
	return -1


## Presses and lets go of a key, as the keyboard would (the screen's own key handler acts).
static func send_key(kc: int) -> void:
	if kc <= 0:
		return
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = kc as Key
		e.keycode = kc as Key
		e.pressed = down
		Input.parse_input_event(e)


## The menus' footer: a thin rule and the key hints, centred. The keycaps sit in the middle
## of what's left under the rule, so they keep the same air above and below (never touching
## a panel's bottom edge): give a panel footer at least 44 px. Returns the hints' hit rects.
static func footer(ci: CanvasItem, r: Rect2, keys: Array, alpha := 1.0, danger := -1) -> Array:
	rule(ci, Vector2(r.position.x + r.size.x * 0.1, r.position.y), r.size.x * 0.8, Color(1, 1, 1, 0.07 * alpha))
	return hint_row(ci, r.position.x, hint_baseline(r.position.y + r.size.y / 2.0), r.size.x, keys, 12, S5, alpha, danger)


## The baseline that vertically centres a key hint (keycap + caption) on `cy`.
static func hint_baseline(cy: float, size := 12) -> float:
	return cy + 0.42 * size - 3.5


# ================================================================ tabs

## Tabs with a sliding amber underline (glides between tabs) and the shoulder-button
## keycaps at both ends. Returns each tab's hit rect. `key` names the underline's motion.
## gap: the space after each label (32; a phone's narrow screen passes less so the row fits).
static func tabs(ci: CanvasItem, x: float, y: float, labels: Array, sel: int, key: String, locked: Array = [],
		full_w := 0.0, bleed := Rect2(), lockable: Array = [], icons := false, nudge: Array = [], gap := 32.0) -> Array:
	var hits: Array = []
	var f := Gfx.heading()
	var fs := 15
	if not Touch.on:      # (a phone taps the tabs: no Q / E caps)
		x += keycap_c(ci, x, y - 5, GameSettings.inst().menu_glyph("TAB_PREV"), 11, 0.8) + S5     # centred on the 15 px labels
	var sx := 0.0
	var sw := 0.0
	for i in labels.size():
		var on := i == sel
		var label: String = labels[i]
		var w := Gfx.text_w(f, label, fs)
		var ic := icon_for(label) if icons and not lite else ""     # (the lite UI: labels only, no extra draws)
		var iw := 20.0 if ic != "" else 0.0
		var r := Rect2(x - 12, y - 22, w + iw + 24, 34)
		hits.append(r)
		var lk: bool = i in locked
		var hk := glide([key, "hover", i], 1.0 if on else 0.0, 20.0)
		if hk > 0.01:
			rrect(ci, Rect2(r.position + Vector2(0, 2), r.size - Vector2(0, 4)), Color(1, 1, 1, 0.045 * hk), R_SM + 2)
		var tc := Color(Gfx.TEXT, 1.0).lerp(Color(Gfx.TEXT_DIM, 0.5 if lk else 0.9), 1.0 - hk)
		if ic != "":
			glyph(ci, ic, Vector2(x + 7, y - 4), 14.0, Color(tc.lerp(ACCENT, 0.6 * hk), tc.a * (0.85 + 0.15 * hk)))
			x += iw
		ci.draw_string(f, Vector2(x, y + 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)
		if lk:
			lock(ci, Vector2(x + w + 10, y - 5), 7, Color(Gfx.TEXT_DIM, 0.8))
		elif i in nudge and not on:     # "something to do here": a small amber dot that breathes
			var br := 0.0 if calm_motion or lite else 0.5 + 0.5 * sin(Gfx.now() * 3.0)
			ci.draw_circle(Vector2(x + w + 6, y - 12), 3.0 + br * 0.8, Color(ACCENT, 0.8 + 0.2 * br))
		if on:
			sx = x - 6 - iw
			sw = w + 12 + iw
		x += w + gap + (16.0 if i in lockable else 0.0)     # lockable tabs keep the lock's room: no jump on unlock
		if lk and gap < 26.0:
			x += 26.0 - gap      # (a tight row: the lock keeps its room)
	if not Touch.on:
		keycap_c(ci, x - 20 + S3, y - 5, GameSettings.inst().menu_glyph("TAB_NEXT"), 11, 0.8)     # S3 clear of the last pill
	# the underline glides to the selected tab
	var ux := glide([key, "ux"], sx, 18.0)
	var uw := glide([key, "uw"], sw, 18.0)
	if bleed.size.x > 0.0:
		ci.draw_rect(Rect2(bleed.position.x, y + 13, bleed.size.x, 1), Color(1, 1, 1, 0.06))
	elif full_w > 0.0:
		ci.draw_rect(Rect2(0, y + 13, full_w, 1), Color(1, 1, 1, 0.06))
	var ur := Rect2(ux, y + 11, uw, 3)
	glow(ci, ur, 1.5, Color(ACCENT, 0.5), 8.0)
	rrect(ci, ur, ACCENT, 1.5)
	return hits


# ================================================================ crew chips
# One language for "who" everywhere (top bar, briefing, lobby, tablet, receipts, loadouts):
# a rounded chip in the player's colour with their seat letter on it. Letters + colours,
# never shapes alone (colour-blind safe). Echoes are the same chip, outlined and hollow.

## A crew chip centred on `c`, `s` px tall. style: "live" (filled), "echo" (outlined, the
## letter in the colour), "gone" (dimmed), "open" (an empty seat). Returns its rect.
static func crew_chip(ci: CanvasItem, c: Vector2, player: String, s := 18.0, style := "live", alpha := 1.0) -> Rect2:
	var col: Color = Gfx.PLAYER.get(player, Gfx.TEXT)
	var r := Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s))
	var rad := s * 0.3
	var fs := int(round(s * 0.62))
	match style:
		"echo":
			var ec := col.lerp(Gfx.GHOST_TINT, 0.35)
			rrect(ci, r, Color(ec, 0.14 * alpha), rad, Color(ec, 0.85 * alpha), 1.5)
			Gfx.text_c(ci, Gfx.bold(), c + Vector2(0, -0.5), player, fs, Color(ec, alpha))
		"gone":
			rrect(ci, r, Color(col, 0.22 * alpha), rad, Color(col, 0.5 * alpha), 1)
			Gfx.text_c(ci, Gfx.bold(), c + Vector2(0, -0.5), player, fs, Color(Gfx.TEXT, 0.55 * alpha))
		"open":
			rrect(ci, r, Color(1, 1, 1, 0.03 * alpha), rad, Color(col, 0.35 * alpha), 1)
			Gfx.text_c(ci, Gfx.bold(), c + Vector2(0, -0.5), player, fs, Color(col, 0.55 * alpha))
		_:
			rrect(ci, r, Color(col, alpha), rad)
			Gfx.text_c(ci, Gfx.bold(), c + Vector2(0, -0.5), player, fs, Color(0.05, 0.06, 0.09, alpha))
	return r


## A small "echo" glyph: a hollow ring with a fading trail (one replaying run).
static func echo_glyph(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_arc(c, s * 0.42, 0, TAU, 20, col, maxf(1.4, s * 0.12), true)
	for i in 2:
		ci.draw_arc(c + Vector2(-s * (0.28 + i * 0.22), 0), s * 0.42, PI * 0.65, PI * 1.35, 10, Color(col, 0.45 - i * 0.2),
			maxf(1.2, s * 0.1), true)


## A labelled count chip: "glyph  Label  N" in a rounded pill. Returns its rect.
static func count_chip(ci: CanvasItem, left: Vector2, h: float, label: String, n: int, col: Color, alpha := 1.0) -> Rect2:
	var fs := 12
	var tw := Gfx.text_w(Gfx.bold(), label, fs)
	var ns := str(n)
	var nw := Gfx.text_w(Gfx.bold(), ns, fs + 1)
	var r := Rect2(left, Vector2(10 + 14 + 8 + tw + 8 + nw + 10, h))
	rrect(ci, r, Color(col, 0.12 * alpha), h / 2.0, Color(col, 0.45 * alpha), 1)
	echo_glyph(ci, Vector2(r.position.x + 17, r.get_center().y), 14, Color(col, alpha))
	ci.draw_string(Gfx.bold(), Vector2(r.position.x + 32, r.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(col, alpha))
	ci.draw_string(Gfx.bold(), Vector2(r.end.x - 10 - nw, r.get_center().y + (fs + 1) * 0.36), ns, HORIZONTAL_ALIGNMENT_LEFT, -1,
		fs + 1, Color(Gfx.TEXT, alpha))
	return r


## A word chip with a small leading glyph (threats, devices): "[glyph] Lasers". Returns its rect.
static func tag_chip(ci: CanvasItem, left: Vector2, glyph_id: String, label: String, col: Color, alpha := 1.0, h := 26.0) -> Rect2:
	var fs := 12
	var tw := Gfx.text_w(Gfx.font(), label, fs)
	var gw := 18.0 if glyph_id != "" else 0.0
	var r := Rect2(left, Vector2(10 + gw + tw + 12, h))
	rrect(ci, r, Color(1, 1, 1, 0.045 * alpha), R_MD, Color(1, 1, 1, 0.08 * alpha), 1)
	if glyph_id != "":
		glyph(ci, glyph_id, Vector2(r.position.x + 18, r.get_center().y), 13.0, Color(col, alpha))
	ci.draw_string(Gfx.font(), Vector2(r.position.x + 10 + gw + 4, r.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT,
		-1, fs, Color(Gfx.TEXT, 0.92 * alpha))
	return r


static func tag_chip_w(glyph_id: String, label: String) -> float:
	return 10 + (18.0 if glyph_id != "" else 0.0) + Gfx.text_w(Gfx.font(), label, 12) + 12


## Tiny line glyphs for heist threats and devices, on an `s`-px box centred on `c`.
static func glyph(ci: CanvasItem, id: String, c: Vector2, s: float, col: Color) -> void:
	var u := s / 2.0
	var w := maxf(1.4, s * 0.11)
	match id:
		"guard":     # a head and shoulders
			ci.draw_circle(c + Vector2(0, -u * 0.38), u * 0.36, col)
			ci.draw_arc(c + Vector2(0, u * 0.75), u * 0.72, PI * 1.05, PI * 1.95, 12, col, w * 1.6, true)
		"camera":    # a body and a lens on a mount
			rrect(ci, Rect2(c + Vector2(-u * 0.8, -u * 0.55), Vector2(u * 1.25, u * 0.8)), col, 2)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(u * 0.45, -u * 0.35), c + Vector2(u * 0.95, -u * 0.6),
				c + Vector2(u * 0.95, u * 0.1), c + Vector2(u * 0.45, -u * 0.05)]), col)
			ci.draw_line(c + Vector2(-u * 0.2, u * 0.25), c + Vector2(-u * 0.2, u * 0.85), col, w, true)
		"laser":     # a zig-zag beam between two posts
			ci.draw_line(c + Vector2(-u, -u * 0.8), c + Vector2(-u, u * 0.8), col, w, true)
			ci.draw_line(c + Vector2(u, -u * 0.8), c + Vector2(u, u * 0.8), col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-u, -u * 0.4), c + Vector2(u, 0), c + Vector2(-u, u * 0.4)]), col, w, true)
		"plate":     # a pressure plate seen from the side
			rrect(ci, Rect2(c + Vector2(-u * 0.9, u * 0.1), Vector2(u * 1.8, u * 0.45)), col, 2)
			ci.draw_line(c + Vector2(0, -u * 0.9), c + Vector2(0, -u * 0.15), col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-u * 0.3, -u * 0.45), c + Vector2(0, -u * 0.15), c + Vector2(u * 0.3, -u * 0.45)]), col, w, true)
		"keypad":    # a 3 x 3 grid of keys
			for i in 9:
				ci.draw_rect(Rect2(c + Vector2((i % 3 - 1) * u * 0.62 - u * 0.2, (i / 3 - 1) * u * 0.62 - u * 0.2), Vector2(u * 0.4, u * 0.4)), col)
		"beam":      # a ray bent by a mirror
			ci.draw_line(c + Vector2(-u, u * 0.6), c + Vector2(0, u * 0.6), col, w, true)
			ci.draw_line(c + Vector2(0, u * 0.6), c + Vector2(0, -u * 0.8), col, w, true)
			ci.draw_line(c + Vector2(-u * 0.45, u * 1.0), c + Vector2(u * 0.45, u * 0.2), col, w * 1.4, true)
		"palm":      # an open hand
			rrect(ci, Rect2(c + Vector2(-u * 0.55, -u * 0.1), Vector2(u * 1.1, u * 0.95)), col, 3)
			for i in 4:
				ci.draw_line(c + Vector2(-u * 0.45 + i * u * 0.3, -u * 0.1), c + Vector2(-u * 0.45 + i * u * 0.3, -u * 0.85), col, w * 1.2, true)
		"wheel":     # a vault wheel
			ci.draw_arc(c, u * 0.8, 0, TAU, 20, col, w, true)
			for i in 3:
				var d := Vector2.from_angle(i * PI / 3.0) * u * 0.8
				ci.draw_line(c - d, c + d, col, w, true)
		"vent":      # slats
			rrect(ci, Rect2(c - Vector2(u * 0.85, u * 0.7), Vector2(u * 1.7, u * 1.4)), Color(0, 0, 0, 0), 2, col, 1.4)
			for i in 3:
				ci.draw_line(c + Vector2(-u * 0.55, -u * 0.35 + i * u * 0.35), c + Vector2(u * 0.55, -u * 0.35 + i * u * 0.35), col, w, true)
		"key":
			ci.draw_arc(c + Vector2(-u * 0.45, 0), u * 0.4, 0, TAU, 14, col, w, true)
			ci.draw_line(c + Vector2(-u * 0.05, 0), c + Vector2(u * 0.95, 0), col, w, true)
			ci.draw_line(c + Vector2(u * 0.65, 0), c + Vector2(u * 0.65, u * 0.4), col, w, true)
		"crate":
			rrect(ci, Rect2(c - Vector2(u * 0.8, u * 0.7), Vector2(u * 1.6, u * 1.4)), Color(0, 0, 0, 0), 2, col, 1.4)
			ci.draw_line(c + Vector2(-u * 0.8, -u * 0.7), c + Vector2(u * 0.8, u * 0.7), col, w, true)
		"talk":      # a speech bubble
			rrect(ci, Rect2(c - Vector2(u * 0.9, u * 0.75), Vector2(u * 1.8, u * 1.15)), col, 3)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.4, u * 0.35), c + Vector2(-u * 0.6, u * 0.95),
				c + Vector2(0, u * 0.35)]), col)
		"relay":     # a switch
			ci.draw_circle(c + Vector2(-u * 0.6, u * 0.4), u * 0.22, col)
			ci.draw_circle(c + Vector2(u * 0.6, u * 0.4), u * 0.22, col)
			ci.draw_line(c + Vector2(-u * 0.6, u * 0.4), c + Vector2(u * 0.5, -u * 0.4), col, w, true)
		"tape":      # two reels
			ci.draw_arc(c + Vector2(-u * 0.45, 0), u * 0.35, 0, TAU, 12, col, w, true)
			ci.draw_arc(c + Vector2(u * 0.45, 0), u * 0.35, 0, TAU, 12, col, w, true)
			ci.draw_line(c + Vector2(-u * 0.45, u * 0.35), c + Vector2(u * 0.45, u * 0.35), col, w, true)
		"lock":
			lock(ci, c, u * 0.9, col)
		"gold":      # a bar
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.9, u * 0.5), c + Vector2(-u * 0.5, -u * 0.35),
				c + Vector2(u * 0.5, -u * 0.35), c + Vector2(u * 0.9, u * 0.5)]), col)
		# ---- interface icons (menus, settings, pause): the same line weight as the mechanics above
		"display", "graphics":     # a monitor on a stand
			rrect(ci, Rect2(c + Vector2(-u * 0.9, -u * 0.75), Vector2(u * 1.8, u * 1.15)), Color(0, 0, 0, 0), 2, col, w)
			ci.draw_line(c + Vector2(0, u * 0.4), c + Vector2(0, u * 0.75), col, w, true)
			ci.draw_line(c + Vector2(-u * 0.45, u * 0.8), c + Vector2(u * 0.45, u * 0.8), col, w, true)
		"quality":   # a four-point sparkle
			sparkle(ci, c, u * 1.15, col)
			sparkle(ci, c + Vector2(u * 0.75, -u * 0.7), u * 0.4, col)
		"volume", "audio", "device":   # a speaker and its waves
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.9, -u * 0.3), c + Vector2(-u * 0.5, -u * 0.3),
				c + Vector2(-u * 0.05, -u * 0.75), c + Vector2(-u * 0.05, u * 0.75), c + Vector2(-u * 0.5, u * 0.3),
				c + Vector2(-u * 0.9, u * 0.3)]), col)
			ci.draw_arc(c + Vector2(-u * 0.05, 0), u * 0.5, -0.8, 0.8, 8, col, w, true)
			if id != "device":
				ci.draw_arc(c + Vector2(-u * 0.05, 0), u * 0.9, -0.8, 0.8, 10, col, w, true)
		"music":     # a quaver
			ci.draw_circle(c + Vector2(-u * 0.35, u * 0.55), u * 0.32, col)
			ci.draw_line(c + Vector2(-u * 0.06, u * 0.55), c + Vector2(-u * 0.06, -u * 0.85), col, w, true)
			ci.draw_line(c + Vector2(-u * 0.06, -u * 0.85), c + Vector2(u * 0.6, -u * 0.45), col, w, true)
		"controls", "gamepad":     # a pad: body, a cross, two buttons
			rrect(ci, Rect2(c + Vector2(-u, -u * 0.55), Vector2(u * 2.0, u * 1.1)), Color(0, 0, 0, 0), u * 0.5, col, w)
			ci.draw_line(c + Vector2(-u * 0.62, 0), c + Vector2(-u * 0.22, 0), col, w, true)
			ci.draw_line(c + Vector2(-u * 0.42, -u * 0.2), c + Vector2(-u * 0.42, u * 0.2), col, w, true)
			ci.draw_circle(c + Vector2(u * 0.35, u * 0.1), u * 0.12, col)
			ci.draw_circle(c + Vector2(u * 0.6, -u * 0.12), u * 0.12, col)
		"mouse":
			rrect(ci, Rect2(c + Vector2(-u * 0.5, -u * 0.85), Vector2(u * 1.0, u * 1.7)), Color(0, 0, 0, 0), u * 0.5, col, w)
			ci.draw_line(c + Vector2(0, -u * 0.6), c + Vector2(0, -u * 0.25), col, w, true)
		"keys", "keyboard":        # a keycap
			rrect(ci, Rect2(c + Vector2(-u * 0.8, -u * 0.7), Vector2(u * 1.6, u * 1.4)), Color(0, 0, 0, 0), 3, col, w)
			ci.draw_line(c + Vector2(-u * 0.4, u * 0.3), c + Vector2(u * 0.4, u * 0.3), col, w, true)
		"toggle":    # a switch, on
			rrect(ci, Rect2(c + Vector2(-u * 0.95, -u * 0.5), Vector2(u * 1.9, u * 1.0)), Color(0, 0, 0, 0), u * 0.5, col, w)
			ci.draw_circle(c + Vector2(u * 0.45, 0), u * 0.3, col)
		"interface", "gameplay":   # three sliders
			for i in 3:
				var yy := (i - 1) * u * 0.6
				ci.draw_line(c + Vector2(-u * 0.9, yy), c + Vector2(u * 0.9, yy), col, w * 0.8, true)
				ci.draw_circle(c + Vector2([-0.35, 0.45, -0.05][i] * u, yy), u * 0.2, col)
		"accessibility", "intel":  # an eye
			var eye := PackedVector2Array()
			for i in 13:
				var t := PI * i / 12.0
				eye.append(c + Vector2(-cos(t) * u * 0.95, -sin(t) * u * 0.55))
			for i in range(11, 0, -1):
				var t := PI * i / 12.0
				eye.append(c + Vector2(-cos(t) * u * 0.95, sin(t) * u * 0.55))
			eye.append(eye[0])
			ci.draw_polyline(eye, col, w, true)
			ci.draw_circle(c, u * 0.26, col)
		"captions":  # a speech bubble with lines
			rrect(ci, Rect2(c - Vector2(u * 0.9, u * 0.7), Vector2(u * 1.8, u * 1.15)), Color(0, 0, 0, 0), 3, col, w)
			ci.draw_line(c + Vector2(-u * 0.5, -u * 0.25), c + Vector2(u * 0.5, -u * 0.25), col, w * 0.8, true)
			ci.draw_line(c + Vector2(-u * 0.5, u * 0.1), c + Vector2(u * 0.2, u * 0.1), col, w * 0.8, true)
		"online":    # a globe
			ci.draw_arc(c, u * 0.85, 0, TAU, 20, col, w, true)
			ci.draw_line(c + Vector2(-u * 0.85, 0), c + Vector2(u * 0.85, 0), col, w * 0.8, true)
			draw_ellipse_arc(ci, c, Vector2(u * 0.38, u * 0.85), col, w * 0.8)
		"skip_guide", "skip":      # skip ahead: two arrowheads and a bar
			for dx in [-0.55, 0.15]:
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2((dx - 0.25) * u, -u * 0.65), c + Vector2((dx + 0.45) * u, 0),
					c + Vector2((dx - 0.25) * u, u * 0.65)]), col)
			ci.draw_line(c + Vector2(u * 0.78, -u * 0.65), c + Vector2(u * 0.78, u * 0.65), col, w * 1.2, true)
		"play", "resume":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.5, -u * 0.75), c + Vector2(u * 0.8, 0), c + Vector2(-u * 0.5, u * 0.75)]), col)
		"settings", "gear":        # a cog: a ring and six teeth
			ci.draw_arc(c, u * 0.5, 0, TAU, 16, col, w * 1.3, true)
			for i in 6:
				var d := Vector2.from_angle(i * TAU / 6.0)
				ci.draw_line(c + d * u * 0.6, c + d * u * 0.95, col, w * 1.8, false)
		"hideout", "house":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-u * 0.95, -u * 0.05), c + Vector2(0, -u * 0.85), c + Vector2(u * 0.95, -u * 0.05)]), col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-u * 0.65, -u * 0.25), c + Vector2(-u * 0.65, u * 0.8), c + Vector2(u * 0.65, u * 0.8),
				c + Vector2(u * 0.65, -u * 0.25)]), col, w, true)
			ci.draw_rect(Rect2(c + Vector2(-u * 0.18, u * 0.25), Vector2(u * 0.36, u * 0.55)), col)
		"restart", "loop":         # an arrow round a circle
			ci.draw_arc(c, u * 0.7, -PI * 0.35, PI * 1.45, 18, col, w * 1.2, true)
			arrow_head(ci, c + Vector2.from_angle(-PI * 0.35) * u * 0.7, -PI * 0.35 + PI / 2.0, u * 0.42, col)
		"title", "leave", "door", "quit":  # a door, ajar
			ci.draw_polyline(PackedVector2Array([c + Vector2(u * 0.2, -u * 0.9), c + Vector2(-u * 0.7, -u * 0.9), c + Vector2(-u * 0.7, u * 0.9),
				c + Vector2(u * 0.2, u * 0.9)]), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.25, -u * 0.75), c + Vector2(u * 0.75, -u * 0.95),
				c + Vector2(u * 0.75, u * 0.95), c + Vector2(-u * 0.25, u * 0.75)]), col)
		"contracts", "folder":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-u * 0.95, u * 0.75), c + Vector2(-u * 0.95, -u * 0.75), c + Vector2(-u * 0.3, -u * 0.75),
				c + Vector2(-u * 0.1, -u * 0.5), c + Vector2(u * 0.95, -u * 0.5), c + Vector2(u * 0.95, u * 0.75), c + Vector2(-u * 0.95, u * 0.75)]), col, w, true)
		"armory", "bag":           # a duffel with its handle
			rrect(ci, Rect2(c + Vector2(-u * 0.95, -u * 0.3), Vector2(u * 1.9, u * 1.05)), Color(0, 0, 0, 0), u * 0.4, col, w)
			ci.draw_arc(c + Vector2(0, -u * 0.3), u * 0.45, PI, TAU, 10, col, w, true)
		"workshop", "wrench":
			ci.draw_line(c + Vector2(-u * 0.7, u * 0.7), c + Vector2(u * 0.25, -u * 0.25), col, w * 1.6, true)
			ci.draw_arc(c + Vector2(u * 0.45, -u * 0.45), u * 0.38, PI * 0.95, PI * 2.55, 12, col, w * 1.4, true)
		"echo_lab", "echo":       # a body and its echo
			ci.draw_arc(c + Vector2(u * 0.25, 0), u * 0.6, 0, TAU, 16, Color(col, col.a * 0.55), w, true)
			ci.draw_circle(c + Vector2(-u * 0.2, 0), u * 0.55, col)
		"crew":      # two heads
			ci.draw_circle(c + Vector2(-u * 0.4, -u * 0.35), u * 0.28, col)
			ci.draw_circle(c + Vector2(u * 0.4, -u * 0.35), u * 0.28, col)
			ci.draw_arc(c + Vector2(-u * 0.4, u * 0.7), u * 0.5, PI * 1.05, PI * 1.95, 10, col, w * 1.5, true)
			ci.draw_arc(c + Vector2(u * 0.4, u * 0.7), u * 0.5, PI * 1.05, PI * 1.95, 10, col, w * 1.5, true)
		"wardrobe", "hanger":
			ci.draw_arc(c + Vector2(0, -u * 0.6), u * 0.22, PI, TAU * 1.1, 8, col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, -u * 0.35), c + Vector2(u * 0.95, u * 0.55), c + Vector2(-u * 0.95, u * 0.55),
				c + Vector2(0, -u * 0.35)]), col, w, true)
		"fence", "coins":          # a stack of coins
			for i in 3:
				rrect(ci, Rect2(c + Vector2(-u * 0.75, u * 0.45 - i * u * 0.45), Vector2(u * 1.5, u * 0.36)), col, u * 0.18)
		"jobs", "board":           # a clipboard
			rrect(ci, Rect2(c + Vector2(-u * 0.75, -u * 0.75), Vector2(u * 1.5, u * 1.7)), Color(0, 0, 0, 0), 2, col, w)
			ci.draw_rect(Rect2(c + Vector2(-u * 0.35, -u * 0.95), Vector2(u * 0.7, u * 0.35)), col)
			ci.draw_line(c + Vector2(-u * 0.4, -u * 0.05), c + Vector2(u * 0.4, -u * 0.05), col, w * 0.8, true)
			ci.draw_line(c + Vector2(-u * 0.4, u * 0.4), c + Vector2(u * 0.2, u * 0.4), col, w * 0.8, true)
		"ping_go", "pin":          # a map pin
			ci.draw_circle(c + Vector2(0, -u * 0.3), u * 0.55, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.48, -u * 0.05), c + Vector2(u * 0.48, -u * 0.05), c + Vector2(0, u * 0.95)]), col)
			ci.draw_circle(c + Vector2(0, -u * 0.3), u * 0.22, Color(0, 0, 0, 0.55))
		"ping_danger", "danger":   # a warning triangle, its mark cut out
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -u * 0.95), c + Vector2(u, u * 0.8), c + Vector2(-u, u * 0.8)]), col)
			ci.draw_line(c + Vector2(0, -u * 0.35), c + Vector2(0, u * 0.25), Color(0, 0, 0, 0.6), w * 1.3)
			ci.draw_circle(c + Vector2(0, u * 0.52), w * 0.7, Color(0, 0, 0, 0.6))
		"ping_wait", "wait":       # a stopwatch
			ci.draw_arc(c + Vector2(0, u * 0.12), u * 0.8, 0, TAU, 20, col, w * 1.2, true)
			ci.draw_rect(Rect2(c + Vector2(-u * 0.22, -u * 1.0), Vector2(u * 0.44, u * 0.22)), col)
			ci.draw_line(c + Vector2(0, u * 0.12), c + Vector2(u * 0.32, -u * 0.25), col, w * 1.2, true)
		_:
			ci.draw_circle(c, u * 0.35, col)


## A ten-point star burst around the origin (points alternate between the two radii), cached
## per size: the alarm shape ("!" bubbles, the spotted pop), jagged where "?" is round, so the
## stages never rest on red vs amber alone.
static func burst_pts(ro: float, ri: float, at := Vector2.ZERO) -> PackedVector2Array:
	var key := Vector2(ro, ri)
	if not _burst_cache.has(key):
		var pts := PackedVector2Array()
		for i in 20:
			pts.append(Vector2.from_angle(-PI / 2 + TAU * i / 20.0) * (ro if i % 2 == 0 else ri))
		_burst_cache[key] = pts
	var out: PackedVector2Array = _burst_cache[key]
	if at == Vector2.ZERO:
		return out
	var moved := PackedVector2Array(out)
	for i in moved.size():
		moved[i] += at
	return moved


static var _burst_cache := {}


## An ellipse outline (the globe's meridian).
static func draw_ellipse_arc(ci: CanvasItem, c: Vector2, r: Vector2, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 17:
		var t := TAU * i / 16.0
		pts.append(c + Vector2(cos(t) * r.x, sin(t) * r.y))
	ci.draw_polyline(pts, col, w, true)


## The icon id for a settings section, a settings tab or a hideout tab ("" = none).
static func icon_for(label: String) -> String:
	return {"DISPLAY": "display", "QUALITY": "quality", "CAMERA": "camera", "VOLUME": "volume", "MUSIC": "music",
		"DEVICE": "device", "HOLD OR TOGGLE": "toggle", "MOUSE": "mouse", "GAMEPAD": "gamepad", "KEY BINDINGS": "keys",
		"INTERFACE": "interface", "ACCESSIBILITY": "accessibility", "CAPTIONS": "captions", "ONLINE": "online",
		"GRAPHICS": "graphics", "AUDIO": "audio", "CONTROLS": "controls", "GAMEPLAY": "gameplay",
		"COMFORT": "accessibility", "VISION": "accessibility", "MOTION": "camera", "SOUND": "captions",
		"Contracts": "contracts", "Intel": "intel", "Armory": "armory", "Workshop": "workshop", "Echo Lab": "echo_lab",
		"Crew": "crew", "Wardrobe": "wardrobe", "Fence": "fence", "Jobs": "jobs"}.get(label, "")


# ================================================================ heist thumbnails

static var _thumbs := {}


## A blueprint thumbnail of a hand-made heist's map (walls, floor, the exit, the loot and the
## crew's spawns), built once per map and cached. Pixel-exact: each cell is a 4 x 4 block.
static func map_thumb(def: Dictionary) -> Texture2D:
	var key := String(def.get("name", ""))
	if _thumbs.has(key):
		return _thumbs[key]
	var rows: Array = def.get("map", [])
	if rows.is_empty():
		return null
	var mw := 0
	for row in rows:
		mw = maxi(mw, String(row).length())
	var img := Image.create(mw, rows.size(), false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var legend: Dictionary = def.get("legend", {})
	for y in rows.size():
		var row := String(rows[y])
		for x in row.length():
			var ch := row[x]
			var col := Color(0.1, 0.16, 0.25, 0.95)        # floor
			match ch:
				"#": col = Color(0.62, 0.8, 1.0, 0.95)
				"~": col = Color(0.03, 0.05, 0.08, 0.9)
				"X": col = Gfx.GOOD
				"$", "G", "J": col = Gfx.GOLD
				"1": col = Gfx.PLAYER["A"]
				"2": col = Gfx.PLAYER["B"]
				"3": col = Gfx.PLAYER["C"]
				"4": col = Gfx.PLAYER["D"]
				".", "c", " ": pass
				_:
					var e: Dictionary = legend.get(ch, {})
					var ty := String(e.get("type", ""))
					if ty == "door" or ch == "L":
						col = Color(0.4, 0.55, 0.75, 0.95)
					elif ty == "laser":
						col = Gfx.DANGER
					elif ty != "":
						col = Color(0.75, 0.9, 1.0, 0.75)
			img.set_pixel(x, y, col)
	img.resize(mw * 4, rows.size() * 4, Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(img)
	_thumbs[key] = tex
	return tex


# ================================================================ glyphs

static func lock(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_arc(c + Vector2(0, -s * 0.35), s * 0.45, PI, TAU, 10, col, maxf(1.2, s * 0.2), true)
	rrect(ci, Rect2(c + Vector2(-s * 0.6, -s * 0.3), Vector2(s * 1.2, s * 0.95)), col, 2)


static func chevron(ci: CanvasItem, c: Vector2, dir: float, col: Color, s := 5.0, w := 1.8) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.5 * dir, -s), c + Vector2(s * 0.5 * dir, 0), c + Vector2(-s * 0.5 * dir, s)]),
		col, w, true)


## A vertical chevron: dir -1 points up, +1 down (scroll hints).
static func chevron_v(ci: CanvasItem, c: Vector2, dir: float, col: Color, s := 5.0, w := 1.8) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-s, -s * 0.5 * dir), c + Vector2(0, s * 0.5 * dir), c + Vector2(s, -s * 0.5 * dir)]),
		col, w, true)


static func check(ci: CanvasItem, c: Vector2, s: float, col: Color, w := 2.0) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-s, 0), c + Vector2(-s * 0.3, s * 0.7), c + Vector2(s, -s * 0.7)]), col, w, true)


# ================================================================ stamps

## A rubber stamp ("BUSTED", "CLEAN") that slams in: scales down from 1.8x with a little
## overshoot, rotated, with a double rule box. `since` = seconds since it was shown.
static func stamp(ci: CanvasItem, c: Vector2, s: String, col: Color, since: float, size := 44, angle := -0.1,
		base := Transform2D.IDENTITY) -> void:
	if since <= 0.0:
		return
	var k := clampf(since / 0.22, 0.0, 1.0)
	var sc := lerpf(1.8, 1.0, ease_out_back(k, 2.2))
	var a := clampf(since / 0.12, 0.0, 1.0)
	var f := Gfx.display()
	var w := Gfx.text_w(f, s, size)
	ci.draw_set_transform_matrix(base * Transform2D(angle, Vector2(sc, sc), 0.0, c))
	var r := Rect2(-w / 2.0 - 18, -size * 0.62, w + 36, size * 1.24)
	glow(ci, r, 6, Color(col, 0.18 * a), 18.0)
	rrect(ci, r, Color(col, 0.08 * a), 6, Color(col, 0.9 * a), 3.0)
	ci.draw_style_box(box(Color(0, 0, 0, 0), 4, Color(col, 0.55 * a), 1.0), r.grow(-6))
	ci.draw_string(f, Vector2(-w / 2.0, size * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, a))
	ci.draw_set_transform_matrix(base)
	# the impact: a quick ring of light
	if since < 0.45 and since > 0.18:
		var q := (since - 0.18) / 0.27
		glow(ci, Rect2(c - Vector2(w / 2.0 + 18, size * 0.62), Vector2(w + 36, size * 1.24)).grow(q * 30.0), 10,
			Color(col, 0.25 * (1.0 - q)), 10.0)


# ================================================================ toasts

## A toast pill that slides up and fades. `age` = seconds since it was posted; life ~2.6 s.
## The colour says what it is: GOOD (a tick: done), DANGER (a cross: refused), GOLD (a "!":
## a warning or a reason) or anything else (an "i": a neutral notice).
static func toast(ci: CanvasItem, c: Vector2, s: String, col: Color, age: float, life := 2.6) -> void:
	if age < 0.0 or age > life:
		return
	var a := ease_out(age / FAST) * clampf((life - age) / 0.35, 0.0, 1.0)
	var y := c.y + (1.0 - ease_out(age / MED)) * 14.0
	var f := Gfx.bold()
	var w := Gfx.text_w(f, s, 13) + 56.0
	var r := Rect2(c.x - w / 2.0, y - 19, w, 38)
	shadow(ci, r, 19, 16.0, 0.5 * a, Vector2(0, 6))
	grad_rrect(ci, r, Color(INK_3, 0.98 * a), Color(INK_2, 0.98 * a), 19)
	ci.draw_style_box(box(Color(0, 0, 0, 0), 19, Color(col, 0.45 * a), 1.0), r)
	ci.draw_circle(r.position + Vector2(20, 19), 8, Color(col, 0.2 * a))
	if col == Gfx.DANGER:
		ci.draw_line(r.position + Vector2(17, 16), r.position + Vector2(23, 22), Color(col, a), 2.0, true)
		ci.draw_line(r.position + Vector2(23, 16), r.position + Vector2(17, 22), Color(col, a), 2.0, true)
	elif col == Gfx.GOOD:
		check(ci, r.position + Vector2(20, 19), 4.0, Color(col, a), 2.0)
	elif col == Gfx.GOLD:
		ci.draw_line(r.position + Vector2(20, 14), r.position + Vector2(20, 20.5), Color(col, a), 2.0, true)
		ci.draw_circle(r.position + Vector2(20, 23.5), 1.2, Color(col, a))
	else:
		ci.draw_circle(r.position + Vector2(20, 14.5), 1.2, Color(col, a))
		ci.draw_line(r.position + Vector2(20, 17.5), r.position + Vector2(20, 24), Color(col, a), 2.0, true)
	ci.draw_string(f, Vector2(r.position.x + 36, y + 5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Gfx.TEXT, a))


## A toast's width (to keep it inside a panel or above a footer).
static func toast_w(s: String) -> float:
	return Gfx.text_w(Gfx.bold(), s, 13) + 56.0


# ================================================================ spinner

## The one "working" spinner: a faint ring with a gold arc chasing round.
static func spinner(ci: CanvasItem, c: Vector2, rad := 18.0, a := 1.0, w := 3.0) -> void:
	var t := Gfx.now() * 4.0
	ci.draw_arc(c, rad, 0.0, TAU, 40, Color(1, 1, 1, 0.08 * a), w, true)
	ci.draw_arc(c, rad, t, t + 1.8, 24, Color(Gfx.GOLD, a), w, true)


# ================================================================ numbers

## 12345 -> "12,345" (counts, rep).
static func num(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("−" if v < 0 else "") + s + out


## A signed delta with a real minus sign: +3 / −1 / 0.
static func signed(v: int) -> String:
	return ("+%d" % v) if v > 0 else ("−%d" % -v if v < 0 else "0")


## A string with ASCII hyphen-minus signs before digits or "$" swapped for U+2212.
static func minus(s: String) -> String:
	var out := ""
	for i in s.length():
		var ch := s[i]
		if ch == "-" and i + 1 < s.length() and (s[i + 1] == "$" or s[i + 1].is_valid_int()) and (i == 0 or s[i - 1] in " (·"):
			ch = "−"
		out += ch
	return out


## Text clipped to `w` px with an ellipsis.
static func fit(f: Font, s: String, size: int, w: float) -> String:
	if Gfx.text_w(f, s, size) <= w:
		return s
	var t := s
	while t.length() > 1 and Gfx.text_w(f, t + "…", size) > w:
		t = t.left(-1)
	return t.strip_edges() + "…"


## A rect hit by the mouse? Mouse helpers for the immediate-mode menus: `hits` is
## [[Rect2, data], ...] from the last draw. Returns the data of the hit, or null.
static func hit(hits: Array, p: Vector2):
	for h in hits:
		if (h[0] as Rect2).has_point(p):
			return h[1]
	return null
