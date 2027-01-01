class_name Gfx
extends RefCounted
## Shared look: a restrained palette (near-black panels, one amber accent), clean
## sans-serif type and small drawing helpers.

const BG := Color(0.026, 0.030, 0.042)
const PANEL := Color(0.05, 0.058, 0.078, 0.9)
const PANEL_EDGE := Color(1, 1, 1, 0.09)
const TEXT := Color(0.93, 0.94, 0.95)
const TEXT_DIM := Color(0.62, 0.65, 0.7)
const GOLD := Color(0.96, 0.74, 0.32)      # accent: amber
## Frame pacing (render only): the process frame that ran the last sim tick. At high frame
## rates the 60 Hz tick lands on every 2nd-3rd frame; optional visual work (HUD redraws,
## body animation, vision-cone rebuilds, the tablet) skips that frame and runs on the next,
## so the tick's frame isn't also the busiest one. Never below 100 fps (every frame ticks).
static var sim_frame := -1


static func busy_frame() -> bool:
	return sim_frame == Engine.get_process_frames() and Engine.get_frames_per_second() >= 100.0


# Team / danger / good colours are variables: the colour-blind palette (settings.gd)
# swaps them on this PC only. Render-only: the simulation never reads them.
static var DANGER := Color(0.94, 0.3, 0.3)
static var GOOD := Color(0.38, 0.86, 0.6)
static var PLAYER := {"A": Color(0.36, 0.64, 0.95), "B": Color(0.95, 0.6, 0.3),
	"C": Color(0.35, 0.85, 0.55), "D": Color(0.92, 0.42, 0.75), "E": Color(0.9, 0.88, 0.82), "F": Color(0.63, 0.5, 0.96)}
static var CONE_CALM := Color(1, 0.85, 0.3)      # guard / camera vision cone: calm .. alert
static var CONE_ALERT := Color(1, 0.15, 0.1)
## Toy look (docs/ART_BIBLE.md): the threat ramp calm -> curious -> alarm of the guards'
## visor lights and the vision cones (Art.threat); the colour-blind palettes swap it too.
static var THREAT := [Color(0.62, 0.86, 1.0), Color(1.0, 0.68, 0.18), Color(1.0, 0.2, 0.22)]
## More meaning-carrying colours the colour-blind palette swaps (scripts/palette.gd): the
## suspicion sign's middle step, laser beams and noise (clatter) rings.
static var WARN := Color(1.0, 0.55, 0.2)
static var LASER := Color(1.0, 0.08, 0.08)
static var NOISE := Color(0.96, 0.74, 0.32)
static var calm_fx := false                      # "Reduce flashing": alarm / police lights pulse slowly
const SEATS := ["A", "B", "C", "D", "E", "F"]   # (E and F: the Rush only, heists take four)
# seat 0 = host
## Colour-blind friendly marker per player: A circle, B triangle, C square, D diamond, E hexagon, F cross.
const SHAPE := {"A": "circle", "B": "triangle", "C": "square", "D": "diamond", "E": "hexagon", "F": "cross"}
const GHOST_TINT := Color(0.62, 0.9, 1.0)

static var _bold: Font
static var _regular: Font
static var _heading: Font
static var _display: Font
static var _caps: Font
static var _boxes := {}


## The bundled UI fonts (assets/fonts, SIL OFL 1.1; see docs/ASSETS.md): the same type on
## Windows, Linux and Steam Deck. A system font (then Godot's own) covers any glyph they lack.
const FONT_DIR := "res://assets/fonts/"
static var _fallback: Font


static func _fallback_font() -> Font:
	if _fallback == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI Symbol", "Segoe UI", "Noto Sans Symbols 2", "Noto Sans", "DejaVu Sans", "Arial"])
		f.fallbacks = [ThemeDB.fallback_font]
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_fallback = f
	return _fallback


static func _file(name: String, more: Array = []) -> Font:
	var f: Font = null
	var msdf := Touch.on and OS.has_feature("web")
	# a phone: the face baked by tools/bake_phone_fonts.gd (these settings, the UI's glyphs already
	# made: generating one at run time cost ~45 ms in the browser, many times that on a phone)
	var baked := FONT_DIR + "msdf/" + name.get_basename() + ".res"
	if msdf and ResourceLoader.exists(baked):
		f = load(baked)
	if f == null:
		f = load(FONT_DIR + name) if ResourceLoader.exists(FONT_DIR + name) else null
	if f == null:
		return _fallback_font()
	# Set up once per file. Changing a property of a FontFile throws its glyph cache away (the glyph
	# textures are freed); a face loaded again for a fallback toggled the mipmaps on the phone, and
	# text recorded before then and not redrawn since (the title's store chip) drew from freed
	# textures: solid blocks instead of letters.
	if f is FontFile and not f.has_meta(&"echo_set_up"):
		var ff := f as FontFile
		ff.set_meta(&"echo_set_up", true)
		if msdf:
			if not ff.has_meta(&"echo_baked"):     # (a baked face is saved set up: a change would drop its glyphs)
				phone_font_setup(ff)
		else:
			ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
			ff.hinting = TextServer.HINTING_LIGHT
			ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
			ff.multichannel_signed_distance_field = false
			ff.generate_mipmaps = true
	f.fallbacks = more + [_fallback_font()]
	return f


## (?stats&hide=glyphs) the glyphs each UI face has made so far, "file: index index ...; ...",
## for tools/bake_phone_fonts.gd (which bakes those ahead for the phone).
static func glyph_dump() -> String:
	var seen := {}
	var out := PackedStringArray()
	var todo: Array = [bold(), font(), heading(), display(), caps()]
	while not todo.is_empty():
		var f = todo.pop_back()
		if f is FontVariation:
			todo.append((f as FontVariation).base_font)
			continue
		if not f is FontFile or seen.has(f):
			continue
		seen[f] = true
		var ff := f as FontFile
		todo.append_array(ff.fallbacks)
		var ids := PackedStringArray()
		for c in ff.get_cache_count():
			for sz in ff.get_size_cache_list(c):
				for g in ff.get_glyph_list(c, sz):
					ids.append(str(g))
		var nm: String = ff.resource_path.get_file() if ff.resource_path != "" else ff.font_name
		out.append("%s: %s" % [nm, " ".join(ids)])
	return "; ".join(out)


## A phone (the browser demo, docs/WEB_DEMO.md): each glyph is drawn once as a distance field and
## scaled to every size, instead of a glyph cache per size and outline (~37 MB of glyph images,
## kept both in the game's memory and on the GPU, for the ~40 sizes the UI and the 3D labels
## use). Range 32: outlines up to 16 px (the intro's captions) stay whole. Desktop keeps the
## hinted per-size glyphs. tools/bake_phone_fonts.gd bakes faces with exactly these settings.
static func phone_font_setup(ff: FontFile) -> void:
	ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	ff.hinting = TextServer.HINTING_LIGHT
	ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	ff.multichannel_signed_distance_field = true
	ff.msdf_pixel_range = 32
	ff.generate_mipmaps = false


## Tabular figures on every face: clocks, money and counters never change width as they count.
static func _var(base: Font, glyph_spacing := 0, top := 0, bottom := 0) -> FontVariation:
	var v := FontVariation.new()
	v.base_font = base
	v.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	v.spacing_glyph = glyph_spacing
	v.spacing_top = top
	v.spacing_bottom = bottom
	return v


## Type system (see ui.gd for the scale): Inter for text and labels, Barlow Condensed
## SemiBold for headings, Barlow Condensed Bold for display type and big numbers, and a
## tracked Inter SemiBold for small capitals labels (eyebrows).
static func bold() -> Font:
	if _bold == null:
		_bold = _var(_file("Inter-SemiBold.ttf"))
	return _bold


## Body text. Its line box is opened up (+3 px) so wrapped text reads at ~1.45x the size.
static func font() -> Font:
	if _regular == null:
		_regular = _var(_file("Inter-Regular.ttf"), 0, 1, 2)
	return _regular


## Condensed face for headings, tabs and row labels.
static func heading() -> Font:
	if _heading == null:
		_heading = _var(_file("BarlowCondensed-SemiBold.ttf", [_file("Inter-SemiBold.ttf")]))
	return _heading


## Bold condensed display face: screen titles, the logo, big figures.
static func display() -> Font:
	if _display == null:
		_display = _var(_file("BarlowCondensed-Bold.ttf", [_file("Inter-Bold.ttf")]))
	return _display


## Small tracked capitals for labels.
static func caps() -> Font:
	if _caps == null:
		_caps = _var(_file("Inter-SemiBold.ttf"), 1)     # tracked: small capitals need air between letters
	return _caps


## Text shaping cache per drawing context. A Font keeps the last 64 strings it shaped (text and
## size); the HUD's layers draw well over 64 strings a face between them, so every re-record
## shaped every string again (HarfBuzz: ~60-90 us a string natively, several times that in the
## browser: 100x a cache hit). font_context(key) makes the faces returned below a set of its own
## for `key` (FontVariation copies over the same font files: the same glyphs, the same look),
## each with its own 64 strings; font_context_end() goes back to the shared set. Render only.
static var _ctx_sets := {}       # key -> [bold, regular, heading, display, caps]
static var _ctx_base: Array = []


static func font_context(key) -> void:
	if _ctx_base.is_empty():
		_ctx_base = [bold(), font(), heading(), display(), caps()]
	var set_: Array = _ctx_sets.get(key, [])
	if set_.is_empty():
		for f: Font in _ctx_base:
			set_.append(f.duplicate())     # (a FontVariation: base font, features and spacing shared)
		_ctx_sets[key] = set_
	_bold = set_[0]
	_regular = set_[1]
	_heading = set_[2]
	_display = set_[3]
	_caps = set_[4]


static func font_context_end() -> void:
	if _ctx_base.is_empty():
		return
	_bold = _ctx_base[0]
	_regular = _ctx_base[1]
	_heading = _ctx_base[2]
	_display = _ctx_base[3]
	_caps = _ctx_base[4]


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


# ---------------------------------------------------------------- any aspect ratio
# The window stretches with aspect "expand": the UI canvas is 1152 x 648 or larger (wider
# on ultrawide, taller on 16:10 / 4:3), never scaled unevenly. The heist HUD lays itself
# out on the whole canvas (corners in the corners); full-screen menus keep their 16:9
# design centred and bleed their backgrounds out to the screen edges.

const DESIGN := Vector2(1152, 648)


## The UI canvas size (>= DESIGN on both axes).
static func ui_size(ci: CanvasItem) -> Vector2:
	var s := ci.get_viewport_rect().size
	if Ui.compact:
		return s          # a phone (Ui.compact): the canvas is the screen, smaller than the design
	return Vector2(maxf(s.x, DESIGN.x), maxf(s.y, DESIGN.y))


## Keeps a full-screen menu Control on the 16:9 design canvas, centred in the window.
static func keep_centered(c: Control) -> void:
	var fit := func() -> void:
		c.set_anchors_preset(Control.PRESET_TOP_LEFT)
		if Ui.compact:      # a phone: the menu gets the whole (smaller) screen and lays out to it
			c.size = ui_size(c)
			c.position = Vector2.ZERO
		else:
			c.size = DESIGN
			c.position = ((ui_size(c) - DESIGN) / 2.0).floor()
		c.queue_redraw()
	fit.call()
	c.get_viewport().size_changed.connect(fit)


## A design-canvas rect of a centred menu, stretched out to the screen edges it touches
## (backgrounds, full-width rules): nothing is left unpainted beside the 16:9 design.
static func bleed(c: Control, r: Rect2) -> Rect2:
	var lo := -c.position
	var hi := ui_size(c) - c.position
	var out := r
	if r.position.x <= 0.0:
		out.position.x = lo.x
	if r.position.y <= 0.0:
		out.position.y = lo.y
	var d := c.size if Ui.compact else DESIGN
	out.end = Vector2(hi.x if r.end.x >= d.x else r.end.x, hi.y if r.end.y >= d.y else r.end.y)
	return out


static func ellipse(ci: CanvasItem, c: Vector2, r: Vector2, col: Color, n := 20) -> void:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	ci.draw_colored_polygon(pts, col)


## Rounded rectangle (filled, optional border). Style boxes are cached: building a
## new StyleBoxFlat per call was a measurable part of the HUD's frame time.
## Layout audit (tests/hud_overlap_test.gd): when it is an array, every plate drawn reports
## [function, its box]. Null in the game.
static var audit = null


static func audit_plate(ci: CanvasItem, r: Rect2, col: Color) -> void:
	if col.a < 0.3 or r.size.x < 12.0 or r.size.y < 7.0:
		return
	for f in get_stack():
		if not String(f["source"]).get_file() in ["gfx.gd", "ui.gd"]:
			audit.append([ci.get_instance_id(), String(f["source"]).get_file() + ":" + String(f["function"]), r])
			return


static func rrect(ci: CanvasItem, r: Rect2, col: Color, radius := 4.0, border := Color(0, 0, 0, 0), bw := 0.0) -> void:
	if audit != null:
		audit_plate(ci, r, col)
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
	rrect(ci, r, bg, hgt / 2.0, Color(fg, 0.16 * fg.a), 1)
	text_c(ci, f, center, s, size, fg)
	return r


## Keyboard key chip + caption, drawn from a left point. Returns the width used.
## (The keycap itself, and gamepad face-button glyphs, live in the design system: ui.gd.)
static func key_hint(ci: CanvasItem, left: Vector2, key: String, caption: String, size := 13, alpha := 1.0) -> float:
	return Ui.key_hint(ci, left, key, caption, size, alpha)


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
		"hexagon":
			for i in 6:
				pts.append(c + Vector2.from_angle(rot + TAU * i / 6.0) * r * 1.12)
		"cross":
			for i in 12:      # a plus: two corners per arm end, one in each notch
				pts.append(c + (Vector2(1.15, [-0.42, 0.42][i % 3]) if i % 3 < 2 else Vector2(0.42, 0.42)).rotated(rot + TAU * (i / 3) / 4.0) * r)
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
	# a star popping in starts at (near) zero size: its points collapse onto one pixel and the
	# polygon can't be triangulated (an engine error, nothing drawn); skip it until visible
	if r < 0.75 or col.a <= 0.0:
		return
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
	if kind == "card":
		ci.draw_rect(Rect2(p + Vector2(-8, -5), Vector2(16, 10)), Color(0.2, 0.55, 0.95))
		ci.draw_rect(Rect2(p + Vector2(-8, -2), Vector2(16, 2.5)), Color(0.1, 0.12, 0.18))
		ci.draw_rect(Rect2(p + Vector2(-6, 1.5), Vector2(4, 2.5)), GOLD)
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


# ================================================================ renderer / driver helpers
# Rendering only (never the simulation). The graphics settings themselves (AA, render
# scale + FSR, shadows, SSAO, fog, vsync, fps cap) live in scripts/settings.gd; these are
# the pieces it can call that need engine-start or crash knowledge. See docs/PERFORMANCE.md.

## Safe mode's look, as settings.gd keys (applied through Settings.set_value when the
## Settings autoload exists): the LOW preset, FXAA, native scale, no upscaler.
const SAFE_SETTINGS := {"preset": 0, "aa": 1, "render_scale": 100.0, "upscaler": 0}


static func is_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## The upscalers this renderer can run (settings "upscaler" indices: 0 bilinear,
## 1 FSR 1.0, 2 FSR 2.2). FSR needs Forward+; Compatibility only scales bilinearly.
static func upscalers_available() -> Array:
	return [0] if is_compatibility() else [0, 1, 2]


static func refresh_rate() -> float:
	var hz := DisplayServer.screen_get_refresh_rate() if DisplayServer.get_name() != "headless" else -1.0
	return hz if hz > 1.0 else 60.0


## A frame cap for even pacing when vsync is off: a whole multiple of the refresh rate
## (2x, e.g. 360 on a 180 Hz panel), so frames land on the same phase of every refresh
## and the GPU queue never fills (lower latency than running flat out). With vsync on,
## 0 (the display paces the frames).
static func suggested_fps_cap(vsync_on: bool) -> int:
	return 0 if vsync_on else int(round(refresh_rate())) * 2


# ---------------------------------------------------------------- renderer choice + safe mode
# The renderer is picked at engine start, before any script runs, so a change applies on
# the next launch. project.godot points application/config/project_settings_override at
# OVERRIDE_PATH; Gfx writes only the [rendering] keys below into it.
# Default chain (no override): Vulkan (Forward+) -> D3D12 -> OpenGL 3.3 (Compatibility)
# -> ANGLE / GLES, via Godot's own rendering_device fallback settings.

## (vars only so tests can point them elsewhere; project.godot names OVERRIDE_PATH)
static var OVERRIDE_PATH := "user://engine_override.cfg"
## Crash detection lives in its own small file, not settings.cfg: settings.gd rewrites
## settings.cfg whole from its own values, which would drop or resurrect the flag.
static var LAUNCH_PATH := "user://launch_state.cfg"
static var allow_restart := true
const RENDERERS := ["auto", "vulkan", "d3d12", "opengl"]
const STABLE_AFTER := 90.0     # s: a session that ran this long counts as "the GPU works"

static var _safe := false
static var _safe_reason := ""
static var _booted := false


## The renderer this session runs on: "vulkan", "d3d12", "metal" or "opengl".
static func current_renderer() -> String:
	if is_compatibility():
		return "opengl"
	return RenderingServer.get_current_rendering_driver_name().to_lower()


## What the next launch will use (see RENDERERS).
static func renderer_choice() -> String:
	var cf := ConfigFile.new()
	if cf.load(OVERRIDE_PATH) != OK:
		return "auto"
	if String(cf.get_value("rendering", "renderer/rendering_method", "")) == "gl_compatibility":
		return "opengl"
	var drv := String(cf.get_value("rendering", "rendering_device/driver.windows", ""))
	return drv if drv in RENDERERS else "auto"


## Picks the renderer for the next launch ("auto" = Vulkan with the fallback chain).
## Returns true when that differs from this session's, i.e. a restart is needed.
static func set_renderer(name: String) -> bool:
	var cf := ConfigFile.new()
	cf.load(OVERRIDE_PATH)
	for k in ["renderer/rendering_method", "rendering_device/driver.windows"]:
		if cf.has_section_key("rendering", k):
			cf.erase_section_key("rendering", k)
	match name:
		"opengl":
			cf.set_value("rendering", "renderer/rendering_method", "gl_compatibility")
		"d3d12":
			cf.set_value("rendering", "renderer/rendering_method", "forward_plus")
			cf.set_value("rendering", "rendering_device/driver.windows", "d3d12")
		"vulkan":
			cf.set_value("rendering", "renderer/rendering_method", "forward_plus")
			cf.set_value("rendering", "rendering_device/driver.windows", "vulkan")
	if cf.get_sections().is_empty() or not cf.has_section("rendering") or cf.get_section_keys("rendering").is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OVERRIDE_PATH))
	else:
		cf.save(OVERRIDE_PATH)
	var now := current_renderer()
	match name:
		"opengl": return now != "opengl"
		"d3d12": return now != "d3d12"
		"vulkan": return now != "vulkan"
	return now == "opengl"       # auto: back to Forward+


## GPU / driver / CPU, for a settings "system info" line or a bug report.
static func adapter_info() -> Dictionary:
	return {"gpu": RenderingServer.get_video_adapter_name(), "vendor": RenderingServer.get_video_adapter_vendor(),
		"api": RenderingServer.get_video_adapter_api_version(), "driver": " ".join(OS.get_video_adapter_driver_info()),
		"renderer": current_renderer(), "method": RenderingServer.get_current_rendering_method(),
		"cpu": OS.get_processor_name(), "threads": OS.get_processor_count(), "refresh": refresh_rate()}


## Call once, first thing at startup (game.gd does). Detects whether the previous launch
## crashed; if it did (within its first STABLE_AFTER seconds, or twice in a row) the game
## switches to safe mode: LOW quality, and the Compatibility (OpenGL) renderer, restarting
## once into it. Returns true when it is restarting (the caller should stop setting up).
static func boot(tree: SceneTree) -> bool:
	if _booted:
		return false
	_booted = true
	var st := ConfigFile.new()
	st.load(LAUNCH_PATH)
	var was_running := bool(st.get_value("launch", "running", false))
	var was_stable := bool(st.get_value("launch", "stable", false))
	var crashes := int(st.get_value("launch", "crashes", 0)) + 1 if was_running else 0
	_safe = bool(st.get_value("launch", "safe_mode", false))
	_safe_reason = String(st.get_value("launch", "reason", ""))
	var entering := false
	if not _safe and was_running and (not was_stable or crashes >= 2):
		_safe = true
		entering = true
		_safe_reason = "The last launch closed unexpectedly%s on %s (%s)." % [
			" right after starting" if not was_stable else " twice in a row",
			String(st.get_value("launch", "renderer", "?")), String(st.get_value("launch", "gpu", "?"))]
		st.set_value("launch", "safe_mode", true)
		st.set_value("launch", "reason", _safe_reason)
		set_renderer("opengl")
	st.set_value("launch", "crashes", crashes)
	st.set_value("launch", "running", true)
	st.set_value("launch", "stable", false)
	st.set_value("launch", "renderer", current_renderer())
	st.set_value("launch", "gpu", RenderingServer.get_video_adapter_name())
	st.save(LAUNCH_PATH)
	if _safe:
		apply_safe_settings(tree)
	if entering and not is_compatibility() and allow_restart:
		push_warning("Gfx: %s Restarting in safe mode (Compatibility renderer, low quality)." % _safe_reason)
		mark_clean_exit()
		OS.set_restart_on_exit(true, OS.get_cmdline_args())
		tree.quit()
		return true
	tree.create_timer(STABLE_AFTER, true, false, true).timeout.connect(_mark_stable)
	return false


## Puts the graphics settings to SAFE_SETTINGS through the Settings autoload (saved in
## user://settings.cfg like any other change, so the player sees and can undo them).
static func apply_safe_settings(tree: SceneTree) -> void:
	var st = tree.root.get_node_or_null("Settings") if tree != null and tree.root != null else null
	if st == null or not st.has_method("set_value"):
		return
	for k in SAFE_SETTINGS:
		st.set_value(k, SAFE_SETTINGS[k])


static func _mark_stable() -> void:
	var st := ConfigFile.new()
	if st.load(LAUNCH_PATH) == OK and bool(st.get_value("launch", "running", false)):
		st.set_value("launch", "stable", true)
		st.set_value("launch", "crashes", 0)
		st.save(LAUNCH_PATH)


## Call on a normal quit (game.gd does, from _exit_tree).
static func mark_clean_exit() -> void:
	if not _booted:
		return
	var st := ConfigFile.new()
	st.load(LAUNCH_PATH)
	st.set_value("launch", "running", false)
	st.save(LAUNCH_PATH)


static func safe_mode_active() -> bool:
	return _safe


## A sentence for the settings menu explaining why safe mode is on ("" when it isn't).
static func safe_mode_reason() -> String:
	return _safe_reason if _safe else ""


## The player turned safe mode off: back to the default renderer chain on the next launch.
## (Quality stays as it is: the player picks it again in the settings menu.)
## Returns true when a restart is needed for the renderer to change.
static func clear_safe_mode() -> bool:
	_safe = false
	_safe_reason = ""
	var st := ConfigFile.new()
	st.load(LAUNCH_PATH)
	st.set_value("launch", "safe_mode", false)
	st.set_value("launch", "reason", "")
	st.set_value("launch", "crashes", 0)
	st.save(LAUNCH_PATH)
	return set_renderer("auto")
