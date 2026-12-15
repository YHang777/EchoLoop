extends SceneTree
## Store key art (poster, box art, super hero, Xbox art) rendered natively at every size from
## the intro's night city (Cinematic's "city" set: Port Veyra, the harbour, Aurum's gold tower)
## with the real crew models (Cute.thief) and their cyan echoes standing on a wet rooftop.
## Needs a GPU (not --headless). Run from the project folder:
##   godot --path . --script res://tools/store_art/key_art.gd -- --no-save [names...] [--out DIR]
## No names = every asset. Names: see ASSETS below. Writes into packaging/store_assets/.

const OUT := "res://packaging/store_assets/"
const CYAN := Color(0.5, 0.93, 1.0)
const AMBER := Color(0.96, 0.74, 0.32)
const INK := Color(0.016, 0.02, 0.032)
const ROOF_Y := 19.62
const P0 := Vector3(49.5, ROOF_Y, 24.6)     # centre of the crew's mark on the roof

## name: [size, scene preset, title mode]
## title: "" none, "center_top", "bottom", "left"
const ASSETS := {
	"hero/superhero_1920x1080": [Vector2i(1920, 1080), "wide", "calm"],
	"hero/superhero_3840x2160": [Vector2i(3840, 2160), "wide", "calm"],
	"logos/poster_720x1080": [Vector2i(720, 1080), "tall", "poster"],
	"logos/poster_1440x2160": [Vector2i(1440, 2160), "tall", "poster"],
	"logos/boxart_1080x1080": [Vector2i(1080, 1080), "square", "box"],
	"logos/boxart_2160x2160": [Vector2i(2160, 2160), "square", "box"],
	"xbox/branded_keyart_584x800": [Vector2i(584, 800), "tall", "keyart"],
	"xbox/titled_hero_1920x1080": [Vector2i(1920, 1080), "wide_titled", "hero_left"],
	"xbox/promo_square_1080x1080": [Vector2i(1080, 1080), "square", ""],
}

var cin: Cinematic
var stage: Node3D
var figs: Array = []
var lights := {}
var out_dir := OUT
var _vp2d: SubViewport


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# ------------------------------------------------------------------ the set

func _setup() -> void:
	cin = Cinematic.new()
	cin.playing = false
	root.add_child(cin)
	await _frames(3)
	cin.seek(cin.shot_mid(0))          # the city set, its environment, runner + drone hidden
	cin.process_mode = Node.PROCESS_MODE_DISABLED
	cin._screen.visible = false
	cin._ui.visible = false
	# no lettering anywhere in the art (neon signs, the AURUM sign): titles are added in 2D only
	for l in cin._world.find_children("*", "Label3D", true, false):
		l.visible = false
	var env: Environment = cin._env
	env.fog_density = 0.0055
	env.tonemap_exposure = 1.2
	stage = Node3D.new()
	cin._world.add_child(stage)
	# warm key from front-left (a street glow bouncing up), soft cool fill, cyan back rim
	var key := SpotLight3D.new()
	key.light_color = Color(1.0, 0.8, 0.55)
	key.light_energy = 7.0
	key.spot_range = 16.0
	key.spot_angle = 32.0
	key.shadow_enabled = true
	key.shadow_blur = 2.0
	stage.add_child(key)
	lights["key"] = key
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.55, 0.65, 1.0)
	fill.light_energy = 0.9
	fill.omni_range = 9.0
	stage.add_child(fill)
	lights["fill"] = fill
	var rim := OmniLight3D.new()
	rim.light_color = CYAN
	rim.light_energy = 3.2
	rim.omni_range = 5.5
	stage.add_child(rim)
	lights["rim"] = rim
	var rim2 := OmniLight3D.new()
	rim2.light_color = Color(1.0, 0.72, 0.4)
	rim2.light_energy = 2.0
	rim2.omni_range = 5.0
	stage.add_child(rim2)
	lights["rim2"] = rim2


func _clear_figs() -> void:
	for f in figs:
		f["root"].queue_free()
	figs.clear()


## One crew member. kind: "live" or "ghost". off: (x, z) from P0 in metres; yaw: radians
## turned from facing the camera direction `face`.
func _fig(col: Color, ghost: bool, off: Vector2, face: Vector3, yaw := 0.0, pose := {}) -> Dictionary:
	var c: Dictionary = Cute.thief(col, ghost, pose.get("look", {}))
	c["seed"] = pose.get("seed", off.x * 1.7)
	stage.add_child(c["root"])
	if ghost:
		for m in c["root"].find_children("*", "GeometryInstance3D", true, false):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var p := P0 + Vector3(off.x, 0, off.y)
	c["root"].position = p
	var d := Vector2(face.x - p.x, face.z - p.z)
	# model forward is -Z: yaw so -Z points at the camera
	c["root"].rotation.y = atan2(-d.x, -d.y) + yaw
	c["amp"] = 0.0
	c["alert_k"] = 0.0
	c["phase"] = 0.0
	Cute.animate_thief(c, 0.0, float(pose.get("t", 0.3)), false, false, pose.get("loot", false), false, false,
		pose.get("focus", false))
	# hand-tuned extras (after the base pose)
	if pose.has("hands"):
		var hs: Array = pose["hands"]
		for i in 2:
			if hs[i] != null:
				c["hands"][i].position = hs[i]
	if pose.has("pupil"):
		for pu in c["pupils"]:
			pu.position.x += float(pose["pupil"].x)
			pu.position.y += float(pose["pupil"].y)
	if pose.has("lean"):
		c["pivot"].rotation.z += float(pose["lean"])
	if pose.has("tilt"):
		c["pivot"].rotation.x += float(pose["tilt"])
	if ghost:
		var glow := OmniLight3D.new()
		glow.light_color = CYAN
		glow.light_energy = 0.7
		glow.omni_range = 2.2
		glow.position = Vector3(0, 0.75, 0)
		glow.shadow_enabled = false
		c["root"].add_child(glow)
	figs.append(c)
	return c


## Crew layout + camera for a scene preset. Returns [cam_pos, cam_look, fov].
func _stage(preset: String) -> Array:
	_clear_figs()
	var A: Color = Gfx.PLAYER["A"]
	var B: Color = Gfx.PLAYER["B"]
	var cam: Vector3
	var look: Vector3
	var fov := 40.0
	# [ghost A off, ghost B off] per preset
	var ga := Vector2(-1.5, -0.75)
	var gb := Vector2(1.5, -0.85)
	match preset:
		"wide", "wide_titled":
			# crew on the right, the harbour and Aurum's tower calmer on the left
			cam = P0 + Vector3(-0.8, 0.85, 6.9)
			look = P0 + Vector3(-1.85, 1.55, -2.0)
			fov = 36.0
			ga = Vector2(-1.55, -0.6)
			gb = Vector2(1.6, -0.75)
		"tall":
			cam = P0 + Vector3(-0.2, 0.42, 4.7)
			look = P0 + Vector3(-0.25, 2.15, 0.0)
			fov = 60.0
		"square":
			cam = P0 + Vector3(-0.3, 0.62, 4.9)
			look = P0 + Vector3(-0.3, 1.45, 0.0)
			fov = 58.0
	var face := cam
	# live crew in front, their echoes a step behind and to the side (the loop's earlier runs)
	_fig(A, true, ga, face, 0.3, {"t": 2.6})
	_fig(B, true, gb, face, -0.3, {"t": 3.3, "look": {"trail": CYAN}})
	_fig(A, false, Vector2(-0.6, 0.2), face, 0.14, {"t": 0.4})
	_fig(B, false, Vector2(0.6, 0.05), face, -0.16, {"t": 1.9, "loot": true})
	# lights follow the crew mark
	var key: SpotLight3D = lights["key"]
	var kp := P0 + Vector3(-2.6, 3.6, 4.2)
	key.position = kp
	key.look_at(P0 + Vector3(0, 0.6, 0), Vector3.UP)
	lights["fill"].position = P0 + Vector3(3.0, 1.2, 3.5)
	lights["rim"].position = P0 + Vector3(-0.6, 1.6, -2.2)
	lights["rim2"].position = P0 + Vector3(1.4, 1.4, -2.0)
	return [cam, look, fov]


# ------------------------------------------------------------------ render + compose

func _render3d(size: Vector2i, preset: String) -> Image:
	var c := _stage(preset)
	var vp: SubViewport = cin._vp
	vp.size = size
	vp.msaa_3d = Viewport.MSAA_8X
	var cam: Camera3D = cin._cam
	cam.fov = c[2]
	cam.keep_aspect = Camera3D.KEEP_HEIGHT if size.x >= size.y else Camera3D.KEEP_WIDTH
	cam.global_transform = Transform3D(Basis(), c[0]).looking_at(c[1], Vector3.UP)
	var attr: CameraAttributesPractical = cin._cam_attr
	attr.dof_blur_near_enabled = false
	attr.dof_blur_far_enabled = false
	await _frames(10)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _compose(photo: Image, title: String) -> Image:
	var size := photo.get_size()
	_vp2d.size = size
	for ch in _vp2d.get_children():
		ch.queue_free()
	var canvas := Control.new()
	canvas.size = Vector2(size)
	var tex := ImageTexture.create_from_image(photo)
	canvas.draw.connect(func(): _draw_art(canvas, tex, Vector2(size), title))
	_vp2d.add_child(canvas)
	canvas.queue_redraw()
	await _frames(3)
	await RenderingServer.frame_post_draw
	var img := _vp2d.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _vgrad(ci: CanvasItem, r: Rect2, top: Color, bot: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bot, bot]))


func _hgrad(ci: CanvasItem, r: Rect2, left: Color, right: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([left, right, right, left]))


func _draw_art(ci: CanvasItem, tex: Texture2D, s: Vector2, title: String) -> void:
	ci.draw_texture_rect(tex, Rect2(Vector2.ZERO, s), false)
	var u := minf(s.x, s.y)
	# soft vignette (corners) for a cinematic frame
	var vk := 0.42
	_vgrad(ci, Rect2(0, 0, s.x, s.y * 0.22), Color(INK, 0.55 * vk * 2.0), Color(INK, 0.0))
	_vgrad(ci, Rect2(0, s.y * 0.78, s.x, s.y * 0.22), Color(INK, 0.0), Color(INK, 0.5 * vk * 2.0))
	_hgrad(ci, Rect2(0, 0, s.x * 0.18, s.y), Color(INK, 0.4 * vk * 2.0), Color(INK, 0.0))
	_hgrad(ci, Rect2(s.x * 0.82, 0, s.x * 0.18, s.y), Color(INK, 0.0), Color(INK, 0.4 * vk * 2.0))
	match title:
		"calm":
			# quiet zones for the Store's overlay (left side and bottom): no text, just shade
			ci.draw_rect(Rect2(0, 0, s.x * 0.22, s.y), Color(INK, 0.6))
			_hgrad(ci, Rect2(s.x * 0.22, 0, s.x * 0.3, s.y), Color(INK, 0.6), Color(INK, 0.0))
			_vgrad(ci, Rect2(0, s.y * 0.7, s.x, s.y * 0.3), Color(INK, 0.0), Color(INK, 0.45))
		"poster":
			_vgrad(ci, Rect2(0, 0, s.x, s.y * 0.34), Color(INK, 0.75), Color(INK, 0.0))
			_title(ci, Vector2(s.x * 0.5, s.y * 0.135), s.x * 0.84, u, true)
		"keyart":
			_vgrad(ci, Rect2(0, 0, s.x, s.y * 0.36), Color(INK, 0.75), Color(INK, 0.0))
			_title(ci, Vector2(s.x * 0.5, s.y * 0.14), s.x * 0.84, u, true)
		"box":
			_vgrad(ci, Rect2(0, 0, s.x, s.y * 0.4), Color(INK, 0.88), Color(INK, 0.0))
			_title(ci, Vector2(s.x * 0.5, s.y * 0.12), s.x * 0.66, u, true)
		"hero_left":
			ci.draw_rect(Rect2(0, 0, s.x * 0.3, s.y), Color(INK, 0.72))
			_hgrad(ci, Rect2(s.x * 0.3, 0, s.x * 0.25, s.y), Color(INK, 0.72), Color(INK, 0.0))
			_title(ci, Vector2(s.x * 0.25, s.y * 0.4), s.x * 0.38, u, true)


## "ECHO LOOP": condensed white caps with cyan echo copies trailing left, an amber rule and
## the line "CO-OP HEISTS WITH YOUR PAST SELF". c = centre of the title's cap height.
func _title(ci: CanvasItem, c: Vector2, max_w: float, u: float, tagline: bool) -> void:
	var f := Gfx.heading()
	var txt := "ECHO LOOP"
	var fs := 200
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	fs = int(fs * max_w / w)
	w = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var asc := f.get_ascent(fs)
	var cap := fs * 0.7
	var base := Vector2(c.x - w / 2.0, c.y + cap / 2.0)
	# shadow for separation from the art
	for k in 4:
		var o := Vector2(0, fs * 0.02 * (k + 1))
		ci.draw_string(f, base + o, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.16))
	for k in range(4, 0, -1):
		var off := Vector2(-k * fs * 0.028, 0)
		ci.draw_string(f, base + off, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(CYAN, 0.3 / k))
	ci.draw_string(f, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.96, 0.97, 0.98))
	var rule_w := w * 0.36
	var rule_h := maxf(2.0, fs * 0.028)
	var ry := base.y + fs * 0.16
	ci.draw_rect(Rect2(c.x - rule_w / 2.0, ry, rule_w, rule_h), AMBER)
	if tagline:
		var tf := Gfx.bold()
		var ts := maxi(10, int(fs * 0.135))
		var tag := "C O - O P   H E I S T S   W I T H   Y O U R   P A S T   S E L F"
		var tw := tf.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
		if tw > max_w:
			ts = int(ts * max_w / tw)
			tw = tf.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
		var ty := ry + rule_h + ts * 1.9
		ci.draw_string(tf, Vector2(c.x - tw / 2.0 + 1, ty + 1), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Color(0, 0, 0, 0.5))
		ci.draw_string(tf, Vector2(c.x - tw / 2.0, ty), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Color(0.86, 0.89, 0.93))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var names: Array = []
	var i := 0
	while i < args.size():
		var a: String = args[i]
		if a == "--out" and i + 1 < args.size():
			out_dir = args[i + 1]
			if not out_dir.ends_with("/"):
				out_dir += "/"
			i += 1
		elif not a.begins_with("--"):
			names.append(a)
		i += 1
	if names.is_empty():
		names = ASSETS.keys()
	await _setup()
	_vp2d = SubViewport.new()
	_vp2d.disable_3d = true
	_vp2d.transparent_bg = false
	_vp2d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp2d)
	for n in names:
		if not ASSETS.has(n):
			push_error("unknown asset " + n)
			continue
		var spec: Array = ASSETS[n]
		var photo := await _render3d(spec[0], spec[1])
		var img := await _compose(photo, spec[2])
		var path: String = out_dir + n + ".png"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()) if path.begins_with("res://") else path.get_base_dir())
		var err := img.save_png(path)
		print("wrote ", path, " ", img.get_size(), " err ", err)
	quit()
