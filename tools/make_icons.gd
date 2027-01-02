extends SceneTree
## Renders the app icon and the Microsoft Store (MSIX) visual assets from the real crew
## model (Cute.thief, seat A blue) on a rounded dark tile with the amber accent.
## Needs a GPU (not --headless). Run from the project folder:
##   godot --path . --script res://tools/make_icons.gd
## Writes:
##   res://icon.png            512 px app icon (project icon, window icon)
##   res://icon.ico            16/32/48/64/128/256 (PNG-compressed entries) for the .exe
##   res://packaging/msix/Assets/*.png   tiles, store logo, splash at every scale

const ASSETS := "res://packaging/msix/Assets"
const BG_TOP := Color(0.085, 0.09, 0.11)
const BG_BOT := Color(0.03, 0.032, 0.04)

var _fig_tex: ImageTexture
var _vp2d: SubViewport


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# ------------------------------------------------------------------ 3D render

func _render_figure() -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 1024)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var stage := Node3D.new()
	vp.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.58, 0.58, 0.66)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	stage.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.7, 0.5, 0)
	key.light_energy = 1.4
	key.light_color = Color(1.0, 0.93, 0.82)
	stage.add_child(key)
	var rim := DirectionalLight3D.new()       # warm amber kicker from behind-left
	rim.rotation = Vector3(-0.3, PI + 0.7, 0)
	rim.light_energy = 1.1
	rim.light_color = Color(1.0, 0.78, 0.42)
	stage.add_child(rim)
	var rim2 := DirectionalLight3D.new()      # cool rim from behind-right
	rim2.rotation = Vector3(-0.35, PI - 0.6, 0)
	rim2.light_energy = 0.8
	rim2.light_color = Color(0.65, 0.78, 1.0)
	stage.add_child(rim2)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-1.2, 1.3, 2.2)
	fill.light_energy = 0.55
	fill.omni_range = 7.0
	stage.add_child(fill)
	var fig := Cute.thief(Gfx.PLAYER["A"], false)
	fig["root"].rotation.y = PI + 0.32      # face the camera, turned a touch
	stage.add_child(fig["root"])
	var cam := Camera3D.new()
	cam.fov = 24.0
	cam.position = Vector3(0, 0.72, 3.35)
	stage.add_child(cam)
	cam.look_at(Vector3(0, 0.47, 0))
	await _frames(8)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	img.convert(Image.FORMAT_RGBA8)
	# crop to the figure's alpha bounds (+ a small pad) so layouts can place it exactly
	var used := img.get_used_rect()
	var pad := 8
	used = used.grow(pad).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	return img.get_region(used)


# ------------------------------------------------------------------ 2D layout

## mode: "icon" rounded tile with margin, "tile" full-bleed square, "wide" full-bleed with
## title, "plain" figure only (transparent, for altform-unplated)
func _compose(size: Vector2i, mode: String) -> Image:
	var ss := 4 if maxi(size.x, size.y) <= 128 else (2 if maxi(size.x, size.y) <= 700 else 1)
	var big := size * ss
	_vp2d.size = big
	for c in _vp2d.get_children():
		c.queue_free()
	var canvas := Control.new()
	canvas.size = Vector2(big)
	var w := float(big.x)
	var h := float(big.y)
	var s := minf(w, h)
	var tile := Rect2(Vector2.ZERO, Vector2(big))
	var radius := 0.0
	if mode == "icon":
		var m := s * 0.03
		tile = Rect2(Vector2(m, m), Vector2(big) - Vector2(m, m) * 2.0)
		radius = s * 0.2
	var fig_h := s * (0.9 if mode == "plain" else 0.7)
	fig_h = minf(fig_h, s * (0.96 if mode == "plain" else 0.82) * _fig_tex.get_height() / _fig_tex.get_width())      # (he is wide)
	var fig_size := Vector2(_fig_tex.get_width(), _fig_tex.get_height()) * (fig_h / _fig_tex.get_height())
	var fig_c := Vector2(w * 0.5, h * (0.5 if mode == "plain" else 0.48))
	if mode == "wide":
		fig_h = minf(h * 0.74, w * 0.42 * _fig_tex.get_height() / _fig_tex.get_width())
		fig_size = Vector2(_fig_tex.get_width(), _fig_tex.get_height()) * (fig_h / _fig_tex.get_height())
		fig_c = Vector2(w * 0.27, h * 0.48)
	var tex := _fig_tex
	canvas.draw.connect(func():
		if mode != "plain":
			_draw_tile(canvas, tile, radius, fig_c, fig_size, s)
		canvas.draw_texture_rect(tex, Rect2(fig_c - fig_size * 0.5, fig_size), false)
		if mode == "wide":
			var f := Gfx.heading()
			var tx := w * 0.5
			var fs := int(h * 0.2)
			var tw := f.get_string_size("TAKE IT BACK", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if tw > w * 0.44:
				fs = int(fs * w * 0.44 / tw)
			canvas.draw_string(f, Vector2(tx, h * 0.53), "TAKE IT BACK", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Gfx.TEXT)
			canvas.draw_rect(Rect2(tx + 2, h * 0.6, w * 0.08, maxf(2.0, h * 0.022)), Gfx.GOLD)
			var sub := "co-op heists with your past self"
			var ss2 := int(h * 0.075)
			var sw := Gfx.font().get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ss2).x
			if sw > w * 0.44:
				ss2 = int(ss2 * w * 0.44 / sw)
			canvas.draw_string(Gfx.font(), Vector2(tx, h * 0.72), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ss2, Gfx.TEXT_DIM))
	_vp2d.add_child(canvas)
	canvas.queue_redraw()
	await _frames(3)
	await RenderingServer.frame_post_draw
	var img := _vp2d.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	if ss > 1:
		img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	return img


func _draw_tile(ci: CanvasItem, r: Rect2, radius: float, fig_c: Vector2, fig_size: Vector2, s: float) -> void:
	# vertical gradient body (rounded): StyleBoxFlat for the AA rounded shape, then a
	# gradient texture clipped by drawing it into the same rounded box via a polygon
	var pts := _rounded_poly(r, radius, 24)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(BG_TOP.lerp(BG_BOT, clampf((p.y - r.position.y) / r.size.y, 0.0, 1.0)))
	ci.draw_polygon(pts, cols)
	# soft amber halo behind the figure
	var glow_r := fig_size.y * 0.62
	var steps := 28
	for i in steps:
		var k := 1.0 - float(i) / steps
		ci.draw_circle(fig_c + Vector2(0, -fig_size.y * 0.04), glow_r * k, Color(Gfx.GOLD, 0.022))
	# the amber display ring under the feet (the wardrobe plinth)
	var feet := fig_c + Vector2(0, fig_size.y * 0.455)
	var rr := Vector2(fig_size.x * 0.52, fig_size.y * 0.07)
	var ring := PackedVector2Array()
	for i in 129:
		var a := TAU * i / 128.0
		ring.append(feet + Vector2(cos(a) * rr.x, sin(a) * rr.y))
	ci.draw_colored_polygon(ring.slice(0, 128), Color(0.0, 0.0, 0.0, 0.3))
	ci.draw_polyline(ring, Color(Gfx.GOLD, 0.25), maxf(2.0, s * 0.028), true)
	ci.draw_polyline(ring, Gfx.GOLD, maxf(1.0, s * 0.011), true)
	# hairline edge highlight
	if radius > 0.0:
		var edge := pts.duplicate()
		edge.append(pts[0])
		ci.draw_polyline(edge, Color(1, 1, 1, 0.08), maxf(1.0, s * 0.006), true)


func _rounded_poly(r: Rect2, radius: float, seg: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if radius <= 0.0:
		return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var corners := [
		[Vector2(r.end.x - radius, r.position.y + radius), -PI / 2],
		[Vector2(r.end.x - radius, r.end.y - radius), 0.0],
		[Vector2(r.position.x + radius, r.end.y - radius), PI / 2],
		[Vector2(r.position.x + radius, r.position.y + radius), PI],
	]
	for c in corners:
		for i in seg + 1:
			var a: float = c[1] + PI / 2 * float(i) / seg
			pts.append(c[0] + Vector2(cos(a), sin(a)) * radius)
	return pts


# ------------------------------------------------------------------ files

func _save(img: Image, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var err := img.save_png(path)
	if err != OK:
		push_error("could not save %s (%d)" % [path, err])


## Writes a Windows .ico whose entries are PNG streams (supported since Vista).
func _save_ico(images: Array, path: String) -> void:
	var blobs: Array[PackedByteArray] = []
	for img in images:
		blobs.append(img.save_png_to_buffer())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_16(0)                   # reserved
	f.store_16(1)                   # type: icon
	f.store_16(images.size())
	var offset := 6 + 16 * images.size()
	for i in images.size():
		var img: Image = images[i]
		f.store_8(0 if img.get_width() >= 256 else img.get_width())
		f.store_8(0 if img.get_height() >= 256 else img.get_height())
		f.store_8(0)                # palette
		f.store_8(0)                # reserved
		f.store_16(1)               # planes
		f.store_16(32)              # bpp
		f.store_32(blobs[i].size())
		f.store_32(offset)
		offset += blobs[i].size()
	for b in blobs:
		f.store_buffer(b)
	f.close()


func _run() -> void:
	root.transparent_bg = true
	await _frames(2)
	_fig_tex = ImageTexture.create_from_image(await _render_figure())
	_vp2d = SubViewport.new()
	_vp2d.transparent_bg = true
	_vp2d.disable_3d = true
	_vp2d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp2d)

	# app icon
	_save(await _compose(Vector2i(512, 512), "icon"), "res://icon.png")
	# the engine's start screen: the icon in the middle of the game's own dark
	var splash := Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
	splash.fill(Color("0a0a10"))
	var tile := await _compose(Vector2i(290, 290), "icon")
	splash.blend_rect(tile, Rect2i(0, 0, 290, 290), Vector2i(815, 395))
	splash.convert(Image.FORMAT_RGB8)
	_save(splash, "res://assets/brand/boot_splash.png")
	var ico: Array = []
	for px in [256, 128, 64, 48, 32, 16]:
		ico.append(await _compose(Vector2i(px, px), "icon"))
	_save_ico(ico, "res://icon.ico")

	# MSIX visual assets (scale-100/125/150/200/400)
	var scales := {100: 1.0, 125: 1.25, 150: 1.5, 200: 2.0, 400: 4.0}
	for sc in scales:
		var k: float = scales[sc]
		_save(await _compose(Vector2i(roundi(44 * k), roundi(44 * k)), "icon"), ASSETS + "/Square44x44Logo.scale-%d.png" % sc)
		_save(await _compose(Vector2i(roundi(150 * k), roundi(150 * k)), "tile"), ASSETS + "/Square150x150Logo.scale-%d.png" % sc)
		_save(await _compose(Vector2i(roundi(310 * k), roundi(150 * k)), "wide"), ASSETS + "/Wide310x150Logo.scale-%d.png" % sc)
		_save(await _compose(Vector2i(roundi(50 * k), roundi(50 * k)), "icon"), ASSETS + "/StoreLogo.scale-%d.png" % sc)
		_save(await _compose(Vector2i(roundi(620 * k), roundi(300 * k)), "wide"), ASSETS + "/SplashScreen.scale-%d.png" % sc)
	# taskbar / Start list sizes
	for px in [16, 24, 32, 48, 256]:
		_save(await _compose(Vector2i(px, px), "icon"), ASSETS + "/Square44x44Logo.targetsize-%d.png" % px)
		_save(await _compose(Vector2i(px, px), "plain"), ASSETS + "/Square44x44Logo.targetsize-%d_altform-unplated.png" % px)
	print("icons done")
	quit()
