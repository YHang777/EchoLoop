extends SceneTree
## Builds the README media in docs/media/ (needs a GPU, not headless):
##   banner.jpg   the intro's "SECOND RUN" crew shot (captions off) with the title over it
##   *.jpg        gallery stills, cropped/resized to <= 1280 px wide from the review shots
## (payout.jpg and hideout_armory.jpg come from the progression branch shots prog_1_payout_won /
## prog_4_armory, resized to 1280 px the same way; this script does not make them.)
## Render the source shots first:
##   godot --path . --script res://tests/shots.gd
##   godot --path . --script res://tests/shots_coop.gd
##   godot --path . --script res://tests/playtest/intro_shots.gd
##   godot --path . --script res://tests/playtest/char_shots.gd
## Run: godot --path . --script res://tests/playtest/readme_media.gd [-- banner | gallery]

const OUT := "res://docs/media/"
const BANNER := Vector2i(1600, 500)
const MAX_W := 1280
const QUALITY := 0.84
const CREW_SHOT := "crew"

## [output name, source png, crop rect in the 1600x900 source (empty = whole frame)]
const GALLERY := [
	["crew_ghost_guard", "res://tests/playtest/shots/c_line_front.png", Rect2i()],
	["third_person_legup", "res://shots/coop_8_vent_legup.png", Rect2i()],
	["intro_echo", "res://tests/playtest/shots/intro_11_echo.png", Rect2i(0, 115, 1600, 670)],
	["tablet_fog", "res://shots/coop_14_tablet.png", Rect2i()],
	["vault_wheel", "res://shots/coop_7_wheel.png", Rect2i()],
	["lockpick_spotter", "res://shots/4b_lockpick_spotter.png", Rect2i(360, 140, 880, 495)],
	["guard", "res://tests/playtest/shots/c_guard_head.png", Rect2i()],
	["police_timer", "res://shots/5b_police_tp.png", Rect2i()],
	["lobby_4p", "res://shots/1b_lobby_host.png", Rect2i(170, 180, 870, 536)],    # (the lobby panel only: never the invite panel, which shows the PC's LAN address)
]


class Art extends Node2D:
	var photo: Texture2D
	var size := Vector2(1600, 500)

	func _draw() -> void:
		var ink := Color(0.024, 0.027, 0.035)
		draw_rect(Rect2(Vector2.ZERO, size), ink)
		# the crew photo, right-aligned at full banner height
		var ph := photo.get_size() * (size.y / photo.get_size().y)
		var x0 := size.x - ph.x
		draw_texture_rect(photo, Rect2(Vector2(x0, 0), ph), false)
		# fade the photo's left edge into the ink panel, plus soft top/bottom vignettes
		var fx := x0 + 400.0
		draw_rect(Rect2(0, 0, x0 + 2, size.y), ink)
		_grad(Rect2(x0, 0, fx - x0, size.y), ink, Color(ink, 0.0), true)
		_grad(Rect2(0, 0, size.x, 70), Color(ink, 0.55), Color(ink, 0.0), false)
		_grad(Rect2(0, size.y - 110, size.x, 110), Color(ink, 0.0), Color(ink, 0.7), false)
		# title, echoed in cyan like the intro's title card
		var f := Gfx.heading()
		var cyan := Color(0.5, 0.93, 1.0)
		var tx := 96.0
		var base := 250.0
		var ts := 108
		for k in range(4, 0, -1):
			draw_string(f, Vector2(tx - k * 8.0, base), "ECHO LOOP", HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Color(cyan, 0.2 / k))
		draw_string(f, Vector2(tx, base), "ECHO LOOP", HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Gfx.TEXT)
		draw_rect(Rect2(tx + 4, base + 26, 150, 3), Gfx.GOLD)
		draw_string(Gfx.bold(), Vector2(tx + 2, base + 82), "A co-op time-loop heist.", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Gfx.TEXT)
		draw_string(Gfx.font(), Vector2(tx + 2, base + 124), "Every loop rewinds. Your past runs join the crew.", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Gfx.TEXT_DIM)
		var tag := "1-4 PLAYERS   ·   ONLINE OR SOLO   ·   GODOT 4"
		draw_string(Gfx.bold(), Vector2(tx + 2, base + 186), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(Gfx.GOLD, 0.9))

	func _grad(r: Rect2, a: Color, b: Color, horizontal: bool) -> void:
		var pts := PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)])
		var cols := PackedColorArray([a, b, b, a]) if horizontal else PackedColorArray([a, a, b, b])
		draw_polygon(pts, cols)


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or "banner" in args:
		await _banner()
	if args.is_empty() or "gallery" in args:
		_gallery()
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _banner() -> void:
	var cin := Cinematic.new()
	cin.playing = false
	cin._caps.clear()                    # a clean frame: no comic captions
	root.add_child(cin)
	await _frames(8)
	var idx := 0
	for i in Cinematic.SHOTS.size():
		if Cinematic.SHOTS[i]["id"] == CREW_SHOT:
			idx = i
	var time := cin.shot_mid(idx)
	for i in 8:
		cin.seek(time)
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	cin.queue_free()
	# keep the 2.39:1 picture between the letterbox bars, trimmed a little top and bottom
	var bar := int(round(frame.get_height() * (1.0 - (frame.get_width() / 2.39) / frame.get_height()) / 2.0))
	var cx := int(frame.get_width() * 0.14)   # trim the left ghost so the title has room
	var crop := frame.get_region(Rect2i(cx, bar + 30, frame.get_width() - cx, frame.get_height() - 2 * bar - 40))
	crop.convert(Image.FORMAT_RGBA8)

	var vp := SubViewport.new()
	vp.size = BANNER
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var art := Art.new()
	art.photo = ImageTexture.create_from_image(crop)
	art.size = Vector2(BANNER)
	vp.add_child(art)
	root.add_child(vp)
	await _frames(4)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(OUT + "banner.jpg", 0.9)
	print("media banner.jpg ", img.get_size())
	vp.queue_free()


func _gallery() -> void:
	for g in GALLERY:
		var path: String = g[1]
		if not FileAccess.file_exists(path):
			push_warning("missing " + path + " (render the source shots first)")
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		var r: Rect2i = g[2]
		if r.size != Vector2i.ZERO:
			img = img.get_region(r)
		if img.get_width() > MAX_W:
			img.resize(MAX_W, int(round(img.get_height() * float(MAX_W) / img.get_width())), Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg(OUT + String(g[0]) + ".jpg", QUALITY)
		print("media ", g[0], ".jpg ", img.get_size())
