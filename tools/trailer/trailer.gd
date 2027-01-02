extends "res://tests/shots_phase2.gd"
## Echo Loop launch trailer: a data-driven sequencer (tools/trailer/sheet.gd SHOTS) that plays
## REAL gameplay. Bots drive the actual simulation (the tests' reference plans), the game renders
## it, and this script only stages each shot, flies the camera, hides or shows the HUD, and draws
## the post effects and kinetic type on top. The story shots are the intro film (Cinematic) seeked
## frame by frame. Everything is a function of the frame counter, so `--write-movie` with
## `--fixed-fps 60` renders it frame-exact; one beat is 32 frames (112.5 BPM).
##
## Full render (tools/trailer/render.ps1 does this plus the music and the encode):
##   godot --path . --write-movie build/trailer/work/trailer.avi --fixed-fps 60 --fullscreen
##         --resolution 1920x1080 --script res://tools/trailer/trailer.gd -- trailer --no-save
## Preview stills (no movie): add `--shots id,id --snap` (or `--snap-all`) -> build/trailer/work/snaps/
## The phone shot is two passes: `--phone --touch --web-dpr=2` at 1560x720 renders the game as a
## phone shows it (the compact layout and the on-screen controls) to build/trailer/work/phone/,
## and the main pass draws those frames inside a plain phone outline.

const Sheet := preload("res://tools/trailer/sheet.gd")
const CYAN := Color(0.5, 0.93, 1.0)
const AMBER := Color(0.96, 0.74, 0.32)
const INK := Color(0.02, 0.024, 0.035)
const RED := Color(0.96, 0.3, 0.28)
const GREEN := Color(0.38, 0.86, 0.6)
const UW := 1152.0          # overlay drawing space (the project's base size; stretched to 1920x1080)
const UH := 648.0
const WORK := "res://build/trailer/work/"
const SNAP_DIR := WORK + "snaps/"
const PHONE_DIR := WORK + "phone/"

## Shots that continue the previous shot's simulation (a preview of one also runs these).
const CHAIN := {
	"short_talk": "short_wheel", "short_clock": "short_talk", "rewind": "short_clock", "wheel_win": "rewind",
	"tablet_ui": "tablet_top", "cuffed": "guard", "rescue": "cuffed",
	"police": "grab", "run1": "police", "run2": "run1", "run3": "run2", "escaped": "run3", "results": "escaped",
}

const FX_SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float zoom = 1.0;
uniform vec2 pan = vec2(0.0);
uniform float smear = 0.0;
uniform float chroma = 0.0;
uniform float desat = 0.0;
uniform float tint = 0.0;
uniform vec4 tint_col : source_color = vec4(0.5, 0.93, 1.0, 1.0);
uniform float scan = 0.0;
uniform float flash = 0.0;
uniform vec4 flash_col : source_color = vec4(1.0);
uniform float fade = 0.0;
uniform float vignette = 0.0;
uniform float grain = 0.0;
uniform float blur = 0.0;
uniform float dim = 0.0;
uniform float red = 0.0;
uniform float ctime = 0.0;
uniform float expo = 1.0;
uniform float lift = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec3 tap(vec2 uv) {
	vec2 ca = vec2(chroma * 0.0035, 0.0);
	if (chroma > 0.001) {
		return vec3(textureLod(screen, uv + ca, blur).r, textureLod(screen, uv, blur).g, textureLod(screen, uv - ca, blur).b);
	}
	return textureLod(screen, uv, blur).rgb;
}

void fragment() {
	vec2 uv = (SCREEN_UV - 0.5) / zoom + 0.5 + pan;
	if (scan > 0.0) {
		float band = floor(uv.y * 54.0);
		uv.x += (hash(vec2(band, floor(ctime * 30.0))) - 0.5) * 0.014 * scan;
		float tear = fract(-ctime * 1.3);
		uv.x += smoothstep(0.04, 0.0, abs(uv.y - tear)) * 0.03 * scan;
	}
	uv = clamp(uv, vec2(0.001), vec2(0.999));
	vec3 c = vec3(0.0);
	if (smear > 0.002) {
		float w = 0.0;
		for (int i = 0; i < 18; i++) {
			float k = float(i) / 17.0 - 0.5;
			float wt = 1.0 - abs(k) * 1.2;
			c += tap(clamp(uv + vec2(k * smear * 0.16, 0.0), vec2(0.001), vec2(0.999))) * wt;
			w += wt;
		}
		c /= w;
	} else {
		c = tap(uv);
	}
	c *= expo;
	c = c + lift * vec3(0.55, 0.7, 0.95) * pow(1.0 - clamp(c, 0.0, 1.0), vec3(3.0));
	c = c / (1.0 + max(c - 0.85, 0.0) * 1.2);
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l), desat);
	c = mix(c, vec3(l) * tint_col.rgb * 1.6 + tint_col.rgb * 0.04, tint);
	if (scan > 0.0) {
		c *= 1.0 - scan * 0.22 * (0.5 + 0.5 * sin(SCREEN_UV.y * 1080.0 * 1.1));
		c += scan * 0.05 * hash(SCREEN_UV * 1000.0 + ctime);
	}
	c = mix(c, c * vec3(1.25, 0.55, 0.5) + vec3(0.06, 0.0, 0.0), red);
	vec2 v = (SCREEN_UV - 0.5) * vec2(1.0, 0.8);
	c *= 1.0 - vignette * smoothstep(0.25, 0.8, length(v) * 1.3);
	c *= 1.0 - dim;
	c += (hash(SCREEN_UV * 1371.0 + fract(ctime * 7.31) * 91.0) - 0.5) * grain;
	c = mix(c, flash_col.rgb, clamp(flash, 0.0, 1.0));
	c *= 1.0 - fade;
	COLOR = vec4(c, 1.0);
}
"""


## Runs after the game's own _process (higher process_priority): owns the camera this frame.
class Late extends Node:
	var tr
	func _process(_d: float) -> void:
		tr._late()


var frames: Array = []          # the frames to render, in order (full: 0..end; preview: chosen shots)
var fi := 0                     # index into frames
var frame := 0
var shot_i := -1
var sh: Dictionary = {}
var lt := 0.0                   # seconds into the shot
var lb := 0.0                   # beats into the shot
var n_frames := 0               # frames in this shot
var cin: Cinematic
var fx_mat: ShaderMaterial
var fx_rect: ColorRect
var ui: Control
var ui_under: Control           # title / end card art: under the post effects
var ci: CanvasItem              # the canvas being drawn on
var ui_layer: CanvasLayer
var late: Late
var plans: Array = []
var sts: Array = []
var _yaw := {}
var _acc := 0.0
var speed := 1.0
var cam_mode := "none"          # free | game | none
var cam_xf := Transform3D()
var cam_fov := 55.0
var ceiling := true
var _cf_pos := Vector3.ZERO     # smoothed follow camera
var _cf_look := Vector3.ZERO
var _cf_init := false
var S := {}                     # per-shot scratch
var only: Array = []
var snap_ids: Array = []
var snap_all := false
var snap_beats: Array = []
var preview := false
var _f_display: Font
var _f_display_light: Font
var _f_ui: Font
var _f_ui_bold: Font
var _whip_dir := 1.0
var rim: DirectionalLight3D       # a cool moonlight rim for the top-down map shots
var _labels: Array = []           # billboard Label3Ds of the current level (speech, tags, marks)
var _hidden: Array = []           # labels hidden this frame (outside the title-safe area)
const SAFE := 0.05                # every speech bubble / tag stays 5 % inside each edge, or is hidden
const RIM_SHOTS := ["tablet_top", "short_clock", "rewind", "tw_pup", "tw_move", "tw_bonus"]
const NO_LABELS := ["tablet_top", "short_clock", "rewind"]   # top-down: speech is clutter at this scale
var _cin_idx := {}
var phone_pass := false           # rendering the phone screen (the game in its compact touch layout)
var _phone_tex: ImageTexture      # main pass: the phone pass's frame for this frame
var _phone_off := -1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		match args[i]:
			"--shots":
				only = Array(args[i + 1].split(","))
				i += 1
			"--snap":
				preview = true
			"--snap-all":
				snap_all = true
			"--at":
				for s in args[i + 1].split(","):
					snap_beats.append(float(s))
				i += 1
			"--phone":
				phone_pass = true
		i += 1
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	AudioServer.set_bus_mute(0, true)          # the score is rendered offline (music.gd)
	_build_layers()
	late = Late.new()
	late.tr = self
	late.process_priority = 1000
	root.add_child(late)
	_fonts()
	if phone_pass:
		only = ["phone"]
		for l in [fx_rect.get_parent(), ui_layer, ui_under.get_parent()]:
			l.visible = false
	_plan_frames()
	print("trailer: %d frames (%.2f s), %d shots" % [frames.size(), frames.size() / 60.0, Sheet.SHOTS.size()])


func _fonts() -> void:
	_f_display = _bahn(700, 78)
	_f_display_light = _bahn(350, 100)
	_f_ui = Gfx.font()
	_f_ui_bold = Gfx.bold()


func _bahn(weight: int, width: int) -> Font:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Bahnschrift", "Segoe UI"])
	sf.font_weight = weight
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	sf.hinting = TextServer.HINTING_NONE
	sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	sf.multichannel_signed_distance_field = false
	var fv := FontVariation.new()
	fv.base_font = sf
	var ts := TextServerManager.get_primary_interface()
	fv.variation_opentype = {ts.name_to_tag("wght"): weight, ts.name_to_tag("wdth"): width}
	return fv


func _build_layers() -> void:
	cin = Cinematic.new()
	cin.playing = false
	root.add_child(cin)
	cin.layer = 50
	cin.visible = false
	for k in Cinematic.SHOTS.size():
		_cin_idx[String(Cinematic.SHOTS[k]["id"])] = k
	rim = DirectionalLight3D.new()
	rim.light_color = Color(0.62, 0.76, 1.0)
	rim.light_energy = 1.1
	rim.shadow_enabled = false
	rim.rotation = Vector3(deg_to_rad(-34.0), deg_to_rad(-135.0), 0.0)
	rim.visible = false
	root.add_child.call_deferred(rim)
	var fl := CanvasLayer.new()
	fl.layer = 90
	root.add_child(fl)
	fx_rect = ColorRect.new()
	fx_rect.position = Vector2.ZERO
	fx_rect.size = Vector2(UW, UH)
	fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh_ := Shader.new()
	sh_.code = FX_SHADER
	fx_mat = ShaderMaterial.new()
	fx_mat.shader = sh_
	fx_rect.material = fx_mat
	fl.add_child(fx_rect)
	var ul := CanvasLayer.new()
	ul.layer = 85
	root.add_child(ul)
	ui_under = Control.new()
	ui_under.position = Vector2.ZERO
	ui_under.size = Vector2(UW, UH)
	ui_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_under.draw.connect(_draw_under)
	ul.add_child(ui_under)
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 95
	root.add_child(ui_layer)
	ui = Control.new()
	ui.position = Vector2.ZERO
	ui.size = Vector2(UW, UH)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(_draw_ui)
	ui_layer.add_child(ui)


func _shot_index(id: String) -> int:
	for k in Sheet.SHOTS.size():
		if Sheet.SHOTS[k]["id"] == id:
			return k
	return -1


func _plan_frames() -> void:
	frames.clear()
	if only.is_empty():
		for f in Sheet.total_frames():
			frames.append(f)
		return
	var want := {}
	for id in only:
		var cur: String = id
		while cur != "":
			want[cur] = true
			cur = CHAIN.get(cur, "")
	for k in Sheet.SHOTS.size():
		if want.has(Sheet.SHOTS[k]["id"]):
			var f0 := int(Sheet.SHOTS[k]["b"]) * Sheet.BEAT_F
			var f1 := (int(Sheet.SHOTS[k]["b"]) + int(Sheet.SHOTS[k]["n"])) * Sheet.BEAT_F
			for f in range(f0, f1):
				frames.append(f)


# ------------------------------------------------------------------ the frame loop

var _calls := 0
var _booted := false
const WARMUP := 30        # frames drawn before the film starts (shaders compile); render.ps1 trims them


func _boot() -> void:
	game.show_paths = false
	game.prog.persist = false
	game.guided_labels = false
	# the first-loop tip cards (training heist 1's coach, first-sight tips) are for players, not the film
	for d in game.find_children("*", "DesignHud", true, false):
		if d.get("_tip_layer") != null:
			d._tip_layer.visible = false
	_booted = true


## The load curtain fades on the wall clock (Movie Maker renders slower than real time): the
## film cuts straight to each shot instead.
func _no_curtain() -> void:
	var cu = game.get("curtain")
	if cu != null and cu.is_up():
		cu._up = false
		cu._wait = false
		cu._hide()


func _process(_delta: float) -> bool:
	_calls += 1
	for l in _hidden:
		if is_instance_valid(l):
			l.visible = true
	_hidden.clear()
	if not _booted:
		if game.prog == null:
			return false
		_boot()
	if _calls <= WARMUP and fi == 0:
		# hold the first frame of the film while everything warms up
		frame = frames[0]
		if shot_i < 0:
			_enter(Sheet.shot_at_frame(frame))
		lt = 0.0
		lb = 0.0
		_hud_mode()
		_update_fx()
		ui.queue_redraw()
		ui_under.queue_redraw()
		if _calls == WARMUP:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(WORK))
			var f := FileAccess.open(WORK + ("phone_offset.txt" if phone_pass else "trailer_offset.txt"), FileAccess.WRITE)
			f.store_string(str(_calls))
			f.close()
			print("trailer: film starts at movie frame ", _calls)
		return false
	if fi >= frames.size():
		return true
	_no_curtain()
	frame = frames[fi]
	var i := Sheet.shot_at_frame(frame)
	if i != shot_i or (fi > 0 and frames[fi - 1] != frame - 1):
		_enter(i)
		_no_curtain()
	var f0 := int(sh["b"]) * Sheet.BEAT_F
	lt = (frame - f0) / 60.0
	lb = float(frame - f0) / Sheet.BEAT_F
	var fn := "_f_" + String(sh["act"])
	if phone_pass and fn == "_f_phone":
		fn = "_f_phone_game"
	if has_method(fn):
		call(fn)
	_hud_mode()
	_update_fx()
	ui.queue_redraw()
	ui_under.queue_redraw()
	_maybe_snap()
	fi += 1
	return false


func _enter(i: int) -> void:
	shot_i = i
	sh = Sheet.SHOTS[i]
	n_frames = int(sh["n"]) * Sheet.BEAT_F
	S = {}
	speed = 1.0
	_acc = 0.0
	_cf_init = false
	cam_mode = "free"
	ceiling = true
	var act: String = sh["act"]
	var is_cin: bool = act in ["story", "endcard"]
	cin.visible = is_cin
	cin._vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_cin else SubViewport.UPDATE_DISABLED
	cin._ui.visible = act == "story"
	game.hud.visible = not is_cin and act != "title"
	game.prog.payout_ui.visible = false
	if game.prog.hideout.visible and act not in ["armory", "wardrobe", "daily"]:
		game.prog.hideout.visible = false
	if act != "lobby":
		_end_lobby()
	game.tablet_up = false
	game.keypad_open = false
	game.third_person = false
	game.ping_wheel = false
	if act not in ["lockpick"]:
		game.lockpick = null
	var t0 := Time.get_ticks_msec()
	if phone_pass and act == "phone":
		act = "phone_game"
	var fn := "_s_" + act
	if has_method(fn):
		call(fn)
	_collect_labels()
	rim.visible = act in RIM_SHOTS
	print("shot %-12s b%3d  %s  setup %d ms  state %s tick %d" % [sh["id"], sh["b"], act, Time.get_ticks_msec() - t0,
		game.state_name(), game.tick])


func _hud_mode() -> void:
	var mode: String = sh.get("hud", "none")
	game.hud._slow.visible = mode == "all"
	game.hud._slow2.visible = mode == "all"     # (timeline, feed, vote pill, result cards)
	game.hud._fast.visible = mode in ["all", "fast"]
	game.fx_turn_start = -10.0
	game.feed.clear()


func _late() -> void:
	if game == null or game.level == null:
		return
	var v: PlayerView = game.local_view()
	if cam_mode == "free":
		v.cam.global_transform = cam_xf
		v.cam.fov = cam_fov
		var mask: int = Game_ALL()
		for p in game.L_ARMS:
			mask &= ~int(game.L_ARMS[p])
		v.cam.cull_mask = mask
		v.arms.visible = false
		game.heist._ceiling_root.visible = ceiling
	elif cam_mode == "game":
		game.heist._ceiling_root.visible = true
	if game.lockpick != null and S.has("pick"):
		_drive_pick()
	_collect_labels()
	_cull_labels(v.cam)


func _collect_labels() -> void:
	_labels.clear()
	for l in game.find_children("*", "Label3D", true, false):
		if (l as Label3D).billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			_labels.append(l)


## Hides (for this frame) every speech bubble / tag whose text box is not fully inside the 5 % safe area.
func _cull_labels(cam: Camera3D) -> void:
	if sh.is_empty() or cam == null or not cam.is_inside_tree():
		return
	var act: String = sh["act"]
	if act in ["story", "title", "endcard", "armory", "wardrobe", "daily", "lobby", "phone"]:
		return
	var vs := cam.get_viewport().get_visible_rect().size
	var k := vs.y / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
	for l in _labels:
		if not is_instance_valid(l):
			continue
		var lb3: Label3D = l
		if not lb3.is_visible_in_tree() or lb3.text.strip_edges() == "":
			continue
		var hide := act in NO_LABELS
		if not hide:
			var wp := lb3.global_position
			if cam.is_position_behind(wp):
				continue
			var c := cam.unproject_position(wp)
			var f: Font = lb3.font if lb3.font != null else ThemeDB.fallback_font
			var sz := f.get_multiline_string_size(lb3.text, HORIZONTAL_ALIGNMENT_CENTER, -1, lb3.font_size)
			sz += Vector2.ONE * lb3.outline_size * 2.0
			var px: float = lb3.pixel_size * lb3.global_transform.basis.get_scale().y
			var half: Vector2
			if lb3.fixed_size:
				half = sz * px * k * 0.5
			else:
				var d := cam.global_position.distance_to(wp)
				half = sz * px * k / maxf(d, 0.01) * 0.5
			var m := vs * SAFE
			hide = c.x - half.x < m.x or c.x + half.x > vs.x - m.x or c.y - half.y < m.y or c.y + half.y > vs.y - m.y
		if hide:
			lb3.visible = false
			_hidden.append(lb3)


func Game_ALL() -> int:
	return 0xFFFFF


func _maybe_snap() -> void:
	var f0 := int(sh["b"]) * Sheet.BEAT_F
	var rel := frame - f0
	var want := ""
	if snap_all or (preview and (only.is_empty() or sh["id"] in only)):
		if rel == 3:
			want = "a"
		elif rel == n_frames / 2:
			want = "b"
		elif rel == n_frames - 3:
			want = "c"
	for b in snap_beats:
		if frame == Sheet.beat_frame(b):
			want = "beat%05.1f" % b
	if want == "":
		return
	var path: String = SNAP_DIR + "%03d_%s_%s.png" % [int(sh["b"]), sh["id"], want]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SNAP_DIR))
	RenderingServer.frame_post_draw.connect(func():
		var img := root.get_texture().get_image()
		img.save_png(path), CONNECT_ONE_SHOT)


# ------------------------------------------------------------------ simulation helpers

func _fresh_plans(p: Array) -> void:
	plans = p
	sts = []
	for k in game.lives.size():
		sts.append({"step": 0})


## Bot input with the body facing where it walks (the test bots always look east).
func _bot() -> Array:
	var ins := bot_inputs(plans, sts)
	for k in ins.size():
		ins[k] = _face_travel(k, ins[k], sts[k])
	return ins


const _ACT_BITS := Actor.INTERACT | Actor.THROW | Actor.PING | Actor.CRACK | Actor.USE_HELD | Actor.DIGIT_MASK


func _face_travel(k: int, f: int, st: Dictionary) -> int:
	var fwd := ((f >> 10) & 7) - Actor.AXIS
	var strafe := ((f >> 13) & 7) - Actor.AXIS
	if fwd != 0 or strafe != 0:
		var dir := Vector2(fwd, strafe).rotated(Actor.q_to_yaw(f & 1023))
		var q := Actor.yaw_to_q(dir.angle())
		var mag := maxi(absi(fwd), absi(strafe))
		f = (f & ~(1023 | (7 << 10) | (7 << 13))) | q | ((mag + Actor.AXIS) << 10) | (Actor.AXIS << 13)
		_yaw[k] = q
		return f
	if st.has("yaw") or (f & _ACT_BITS) != 0:
		_yaw[k] = f & 1023
		return f
	if _yaw.has(k):
		f = (f & ~1023) | int(_yaw[k])
	return f


func _sim(n: int, fn := Callable()) -> void:
	for k in n:
		if not game.is_playing():
			return
		game.sim_tick(fn.call() if fn.is_valid() else _bot())


## Runs `speed` ticks per frame on average (speed ramps).
func _sim_frame(fn := Callable()) -> void:
	_acc += speed
	var n := int(floor(_acc))
	_acc -= n
	_sim(n, fn)


func _new_attempt(level_idx: int, n: int, variant := true) -> void:
	game.variant_override = BASE_LAYOUT.duplicate() if variant else {}
	game.set_players(n)
	game.load_level(level_idx)
	_yaw.clear()


func _start_loop() -> void:
	game.start_turn()
	game.freeze_ticks = 0
	# the echoes' action labels ("A1 climb 0:02") clutter a clean frame: keep the dots, drop the text
	for l in game.heist._paths_root.find_children("*", "Label3D", true, false):
		l.visible = false


## Plays a whole loop (or up to a tick) with bots, then ends it (everyone votes "done").
func _run_loop(p: Array, until_tick := 1 << 30) -> void:
	_start_loop()
	_fresh_plans(p)
	var cap := 0
	while game.is_playing() and game.tick < until_tick and cap < 20000:
		cap += 1
		game.sim_tick(_bot())
	_close_loop()


func _close_loop() -> void:
	var cap := 0
	while game.is_playing() and cap < 100:
		cap += 1
		var ins: Array = []
		for l in game.lives:
			ins.append(Actor.NEUTRAL | Actor.END)
		game.sim_tick(ins)
	if game.state_name() == "REWIND":
		game._show_briefing()


func _until(cond: Callable, cap := 6000) -> void:
	for k in cap:
		if cond.call() or not game.is_playing():
			return
		game.sim_tick(_bot())


func _settle_visuals() -> void:
	# doors / plates snap to their state (the cut hides the jump)
	for d in game.heist._doors:
		var open := false
		if d["lock"]:
			open = game.level._lock_at[d["cell"]]["open"]
		else:
			open = game.level._door_at[d["cell"]]["open"]
		d["open"] = 1.0 if open else 0.0


# ------------------------------------------------------------------ camera helpers

## A point in cell coordinates (x, y may be fractional) at height h metres.
func W(x: float, y: float, h: float) -> Vector3:
	return Vector3(x * 2.0 + 1.0, h, y * 2.0 + 1.0)


func AP(a: Actor, h := 0.0) -> Vector3:
	return Heist3D.p3(game.heist.render_pos(a), h)


func _look_xf(pos: Vector3, look: Vector3) -> Transform3D:
	var up := Vector3.UP
	if absf((look - pos).normalized().dot(Vector3.UP)) > 0.98:
		up = Vector3(0, 0, -1)
	return Transform3D(Basis(), pos).looking_at(look, up)


func _ease(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k) * 0.7 + k * 0.3


## A camera move over the whole shot: [from_pos, from_look, to_pos, to_look].
func _dolly(a_pos: Vector3, a_look: Vector3, b_pos: Vector3, b_look: Vector3, fov := 55.0, fov_b := -1.0) -> void:
	var e := _ease(lt * 60.0 / n_frames)
	cam_xf = _look_xf(a_pos.lerp(b_pos, e), a_look.lerp(b_look, e))
	cam_fov = lerpf(fov, fov if fov_b < 0.0 else fov_b, e)


## Smoothed follow: eases toward the wanted position / look point.
func _follow(want_pos: Vector3, want_look: Vector3, fov := 55.0, k := 6.0) -> void:
	if not _cf_init:
		_cf_pos = want_pos
		_cf_look = want_look
		_cf_init = true
	var a := 1.0 - exp(-k / 60.0)
	_cf_pos = _cf_pos.lerp(want_pos, a)
	_cf_look = _cf_look.lerp(want_look, a * 1.4)
	cam_xf = _look_xf(_safe_cam(_cf_look, _cf_pos), _cf_look)
	cam_fov = fov


## Pulls a camera in from `want` toward `from` until it is out of any wall.
func _safe_cam(from: Vector3, want: Vector3) -> Vector3:
	var lv: Level = game.level
	var d := want - from
	var len := d.length()
	var t := 0.0
	var ok := want
	if len < 0.01:
		return want
	while t <= len:
		var q := from + d.normalized() * t
		var c := Vector2(q.x, q.z) / Heist3D.S
		var blocked := false
		for o in [Vector2(-3, -3), Vector2(3, -3), Vector2(-3, 3), Vector2(3, 3)]:
			var cc := Level.cell_of(c + o)
			if lv.tile_at(cc) == Level.WALL or lv._closed(cc) and not lv._solid.has(cc):
				blocked = true
		if blocked and t > 0.5:
			return from + d.normalized() * maxf(t - 0.35, 0.6)
		t += 0.1
	return ok


## The middle of the live crew plus any echoes near them (for group shots).
func _crowd(r_cells := 4.0) -> Vector3:
	var c := Vector2.ZERO
	for a in game.lives:
		c += game.heist.render_pos(a)
	c /= maxf(game.lives.size(), 1)
	var sum: Vector2 = c * game.lives.size()
	var n: int = game.lives.size()
	for g in game.ghosts:
		var p: Vector2 = game.heist.render_pos(g)
		if p.distance_to(c) < r_cells * Level.TILE:
			sum += p
			n += 1
	return Heist3D.p3(sum / n, 0.0)


# ------------------------------------------------------------------ STORY (the intro film)

func _s_story() -> void:
	cam_mode = "none"
	S["film"] = sh["film"]


func _f_story() -> void:
	var film: Array = S["film"]
	var k: int = _cin_idx[film[0]]
	cin.seek(cin._starts[k] + float(film[1]) + lt * float(film[2]))
	cin._hint = 0.0


# ------------------------------------------------------------------ TITLE

func _s_title() -> void:
	cam_mode = "none"


# ------------------------------------------------------------------ ONE BODY SHORT (heist 4, loop 1)

func _s_short_wheel() -> void:
	_new_attempt(H4, 2)
	_start_loop()
	var P: Dictionary = h4_plans()
	_fresh_plans([P["a1"], P["b1"]])
	var b1: Array = P["b1"]
	_until(func(): return sts[1]["step"] >= b1.size(), 5000)
	_sim(20)
	_settle_visuals()


func _f_short_wheel() -> void:
	_sim_frame()
	_dolly(W(48.4, 25.35, 0.95), W(45.0, 23.5, 0.8), W(47.5, 25.4, 0.85), W(45.1, 23.4, 0.82), 52.0, 48.0)


func _f_short_talk() -> void:
	_sim_frame()
	var a: Actor = game.lives[0]
	var p := AP(a)
	_dolly(p + Vector3(1.25, 1.5, -2.6), W(46.0, 18.6, 0.9), p + Vector3(0.9, 1.35, -2.1), W(46.0, 18.8, 0.85), 50.0, 46.0)


func _f_short_clock() -> void:
	var left := n_frames - int(lt * 60.0)
	var need: int = game.loop_ticks - game.tick
	speed = float(need) / maxf(left - 2, 1)
	_sim_frame()
	ceiling = false
	_dolly(W(45.5, 24.5, 12.0), W(45.5, 19.5, 0.0), W(45.5, 23.5, 10.0), W(45.5, 19.5, 0.0), 50.0, 54.0)


# ------------------------------------------------------------------ REWIND

func _s_rewind() -> void:
	# make sure the loop is over and the rewind is running
	_sim(4000, func():
		var ins: Array = []
		for l in game.lives:
			ins.append(Actor.NEUTRAL)
		return ins)
	if game.state_name() != "REWIND":
		push_warning("rewind: state is %s" % game.state_name())
	S["steps"] = 0


func _f_rewind() -> void:
	# 49 of the 50 rewind steps over the shot (the 50th opens the briefing: done off screen)
	var want := int(floor(lt * 60.0 / (n_frames - 4) * 49.0))
	while S["steps"] < mini(want, 49) and game.state_name() == "REWIND":
		game._rewind_step()
		S["steps"] += 1
	ceiling = false
	var e := _ease(lt * 60.0 / n_frames)
	var c := W(29.0, 16.0, 0.0)
	var ang := lerpf(-0.25, 0.1, e)
	var pos := c + Vector3(sin(ang) * 30.0, lerpf(70.0, 52.0, e), cos(ang) * 30.0)
	cam_xf = _look_xf(pos, c)
	cam_fov = 52.0


# ------------------------------------------------------------------ LOOP 2: the echoes do it

func _s_wheel_win() -> void:
	if game.state_name() == "REWIND":
		while game.state_name() == "REWIND":
			game._rewind_step()
	_start_loop()
	var P: Dictionary = h4_plans()
	_fresh_plans([P["a2"], []])
	var a: Actor = game.lives[0]
	_until(func(): return a.position.y > Level.center(Vector2i(44, 20)).y + 6.0 and a.position.x > Level.center(Vector2i(44, 20)).x, 5000)
	_settle_visuals()
	S["hold_at"] = -1.0


func _f_wheel_win() -> void:
	var wh: Dictionary = game.level.wheels[0]
	if wh["holders"] >= wh["need"] and S["hold_at"] < 0.0:
		S["hold_at"] = lb
	if S["hold_at"] >= 0.0 and not wh["done"]:
		# land the wheel's last turn on beat 7 of the shot
		var left_f := maxf((7.0 - lb) * Sheet.BEAT_F, 1.0)
		var need := float(int(wh["total"]) - int(wh["progress"])) / (4.0 + maxi(0, int(wh["holders"]) - int(wh["need"])))
		speed = clampf(need / left_f, 0.6, 3.0)
	else:
		speed = 1.0
	_sim_frame()
	_dolly(W(48.3, 25.35, 0.9), W(45.0, 23.6, 0.78), W(47.2, 25.4, 0.75), W(45.0, 23.7, 0.85), 54.0, 47.0)


func _s_crew_echo() -> void:
	_new_attempt(H4, 2)
	var P: Dictionary = h4_plans()
	_run_loop([P["a1"], P["b1"]], 60 * 12)
	_start_loop()
	_fresh_plans([[{"walk": true}, {"go": Vector2i(8, 6)}], [{"walk": true}, {"go": Vector2i(7, 4)}, {"go": Vector2i(9, 4)}]])
	_sim(36)
	_settle_visuals()


func _f_crew_echo() -> void:
	_sim_frame()
	var c := _crowd(3.5)
	_follow(_safe_cam(c + Vector3(0, 0.8, 0), c + Vector3(-1.2, 1.25, 4.6)), c + Vector3(0, 0.6, 0), 50.0, 2.5)


func _s_tablet_top() -> void:
	_new_attempt(H4, 2)
	var P: Dictionary = h4_plans()
	_run_loop([P["a1"], P["b1"]], 60 * 26)
	_start_loop()
	_fresh_plans([P["a2"], []])
	_sim(60 * 7)
	_settle_visuals()


func _f_tablet_top() -> void:
	_sim_frame()
	ceiling = false
	var e := _ease(lt * 60.0 / n_frames)
	var c := W(25.5, 14.5, 0.0)
	cam_xf = _look_xf(c + Vector3(0, lerpf(78.0, 60.0, e), 0.01), c)
	cam_xf.basis = Basis(Vector3.UP, lerpf(0.12, 0.0, e)) * cam_xf.basis
	cam_fov = 50.0


func _f_tablet_ui() -> void:
	_sim_frame()
	game.tablet_up = true
	cam_mode = "game"
	S["zoom"] = lerpf(1.0, 1.07, _ease(lt * 60.0 / n_frames))


# ------------------------------------------------------------------ MONTAGE

func _s_code_note() -> void:
	_new_attempt(H4, 2)
	_start_loop()
	_face(game.lives[0], Vector2i(31, 2), 0.45, 0.0, -0.22)
	_put(game.lives[1], Vector2i(40, 5))
	cam_mode = "game"
	game.sim_tick([Actor.NEUTRAL | Actor.yaw_to_q(-PI / 2), Actor.NEUTRAL])


func _f_code_note() -> void:
	S["zoom"] = lerpf(1.0, 1.06, _ease(lt * 60.0 / n_frames))


func _s_code_pad() -> void:
	_new_attempt(H4, 2)
	_start_loop()
	_face(game.lives[0], Vector2i(35, 12), 0.9)
	_put(game.lives[1], Vector2i(40, 5))
	cam_mode = "game"
	game.keypad_open = true
	game.keypad_typed = ""
	var kp: Dictionary = game.level.keypads[0]
	S["code"] = game.level.codes[kp["code"]]
	S["typed"] = 0
	S["yaw"] = Actor.yaw_to_q(game.local_view().yaw)


func _f_code_pad() -> void:
	game.keypad_open = true
	var want := clampi(int(floor(lb / 0.5)) + 1, 0, (S["code"] as Array).size())
	var ins := [Actor.NEUTRAL & ~1023 | int(S["yaw"]), Actor.NEUTRAL]
	if S["typed"] < want:
		var d: int = S["code"][S["typed"]]
		ins[0] |= Actor.digit_bits(d)
		S["typed"] += 1
		game.keypad_typed = ""
		for k in S["typed"]:
			game.keypad_typed += str(S["code"][k])
	game.sim_tick(ins)
	S["zoom"] = lerpf(1.0, 1.04, _ease(lt * 60.0 / n_frames))


func _s_legup() -> void:
	_new_attempt(H4, 2)
	_start_loop()
	var lv: Level = game.level
	var v: Dictionary = lv.vents[0]
	S["vent"] = v
	var front: Vector2i = v["front"]
	_put(game.lives[0], front)
	_put(game.lives[1], front + Vector2i(-2, 2))
	S["yaw"] = Actor.yaw_to_q(Vector2(v["cell"] - front).angle())
	_fresh_plans([[], [{"walk": true}, front + Vector2i(-1, 1), front + Vector2i(0, 1)]])
	S["pressed"] = false
	# (a 2-beat shot: B walks up before the cut)
	var yq: int = S["yaw"]
	for k in 240:
		if sts[1]["step"] >= 3:
			break
		var ins := _bot()
		ins[0] = Actor.NEUTRAL & ~1023 | yq | Actor.USE_HELD
		game.sim_tick(ins)


func _f_legup() -> void:
	var yq: int = S["yaw"]
	_sim_frame(func():
		var ins := _bot()
		ins[0] = Actor.NEUTRAL & ~1023 | yq | Actor.USE_HELD
		if sts[1]["step"] >= 3:
			ins[1] = Actor.NEUTRAL & ~1023 | yq
			if lb >= 0.5 and not S["pressed"]:
				ins[1] |= Actor.INTERACT
				S["pressed"] = true
		return ins)
	var v: Dictionary = S["vent"]
	var f: Vector2i = v["front"]
	_dolly(W(f.x - 2.7, f.y + 2.35, 1.3), W(f.x + 0.55, f.y - 0.1, 0.9), W(f.x - 2.3, f.y + 2.0, 1.15), W(f.x + 0.6, f.y - 0.15, 1.05), 50.0, 46.0)


func _s_talk() -> void:
	_new_attempt(H4, 2)
	_start_loop()
	var lv: Level = game.level
	var A: Actor = game.lives[0]
	var B: Actor = game.lives[1]
	_put(B, Vector2i(46, 16))
	_put(A, Vector2i(41, 20))
	var N := Actor.NEUTRAL
	var hold := N | Actor.USE_HELD | Actor.yaw_to_q(PI / 2)
	_until_state(lv.guards[1], Level.G_TALK, 200, [N, hold])
	for k in 30:
		game.sim_tick([N, hold])
	_fresh_plans([[{"walk": true}, Vector2i(44, 20), Vector2i(45, 20), Vector2i(45, 22)], []])
	S["hold"] = hold
	_settle_visuals()


func _f_talk() -> void:
	var hold: int = S["hold"]
	_sim_frame(func():
		var ins := _bot()
		ins[1] = hold
		return ins)
	_dolly(W(41.3, 18.6, 1.15), W(46.0, 18.7, 1.0), W(41.9, 18.75, 1.1), W(46.0, 18.9, 0.95), 52.0, 48.0)


func _s_dualkey() -> void:
	_new_attempt(H4, 2)
	_start_loop()
	# both already at their keys (38,17) and (48,17), facing them; they turn together on beat 2
	_put(game.lives[0], Vector2i(38, 16), Vector2(0, 6))
	_put(game.lives[1], Vector2i(48, 16), Vector2(0, 6))
	game.lives[0].facing = Vector2.DOWN
	game.lives[1].facing = Vector2.DOWN
	_fresh_plans([[], []])
	S["pressed"] = false
	S["down"] = Actor.yaw_to_q(PI / 2)
	var dq: int = S["down"]
	for k in 4:
		game.sim_tick([Actor.NEUTRAL & ~1023 | dq, Actor.NEUTRAL & ~1023 | dq])
	_settle_visuals()


func _f_dualkey() -> void:
	var dq: int = S["down"]
	_sim_frame(func(): return [Actor.NEUTRAL & ~1023 | dq, Actor.NEUTRAL & ~1023 | dq])
	# close on A at the left key, a slow push
	_dolly(W(39.7, 14.3, 1.3), W(38.0, 16.5, 0.75), W(39.3, 14.8, 1.15), W(38.0, 16.5, 0.8), 48.0, 44.0)


func _s_dualkey_b() -> void:
	_s_dualkey()
	S.erase("pressed")      # both keys turn on the cut


func _f_dualkey_b() -> void:
	var dq := Actor.yaw_to_q(PI / 2)
	var press := not S.has("pressed")
	S["pressed"] = true
	_sim_frame(func():
		var ins := [Actor.NEUTRAL & ~1023 | dq, Actor.NEUTRAL & ~1023 | dq]
		if press:
			ins[0] |= Actor.INTERACT
			ins[1] |= Actor.INTERACT
		return ins)
	# whip to B at the right key on the turn; the door between them opens behind (left)
	_dolly(W(49.7, 14.1, 1.35), W(46.2, 16.6, 0.8), W(49.9, 14.6, 1.2), W(45.6, 16.7, 0.85), 50.0, 46.0)


func _s_crate() -> void:
	_new_attempt(H4, 3)
	_start_loop()
	var lv: Level = game.level
	# the vault annexe (36-40, 22-28) behind the wheel door: no guard walks in here
	var cp: Vector2 = lv.crates[0]["pos"]
	_place(game.lives[1], cp + Vector2(0, -22))
	_place(game.lives[2], cp + Vector2(0, 22))
	_place(game.lives[0], Level.center(Vector2i(36, 22)))
	var N := Actor.NEUTRAL
	var hb := N & ~1023 | Actor.USE_HELD | Actor.yaw_to_q(PI / 2)
	var hc := N & ~1023 | Actor.USE_HELD | Actor.yaw_to_q(-PI / 2)
	game.lives[1].facing = Vector2.DOWN
	game.lives[2].facing = Vector2.UP
	game.lives[0].facing = Vector2(1, 0.4).normalized()
	for k in 3:
		game.sim_tick([N, N & ~1023 | Actor.yaw_to_q(PI / 2), N & ~1023 | Actor.yaw_to_q(-PI / 2)])
	S["hb"] = hb
	S["hc"] = hc
	S["c0"] = Heist3D.p3(cp, 0.0)


func _f_crate() -> void:
	var N := Actor.NEUTRAL
	var hb: int = S["hb"]
	var hc: int = S["hc"]
	var a_face := N & ~1023 | Actor.yaw_to_q(Vector2(1, 0.4).angle())
	_sim_frame(func():
		if lb < 0.25:
			# grab on the quarter beat
			return [a_face, N & ~1023 | Actor.yaw_to_q(PI / 2), N & ~1023 | Actor.yaw_to_q(-PI / 2)]
		if lb < 0.6:
			return [a_face, hb, hc]
		# carry it south together: B walks forward, C backs up
		return [a_face, Actor.encode(1, 0, Actor.yaw_to_q(PI / 2), false, false, false) | Actor.USE_HELD,
			Actor.encode(-1, 0, Actor.yaw_to_q(-PI / 2), false, false, false) | Actor.USE_HELD])
	var cp: Vector2 = game.level.crates[0]["pos"]
	var c3 := Heist3D.p3(cp, 0.0)
	var mid: Vector3 = (S["c0"] as Vector3).lerp(c3, 0.85)
	_follow(mid + Vector3(4.3, 1.5, 2.4), mid + Vector3(-0.2, 0.5, 0.2), 54.0, 3.0)


func _s_plate() -> void:
	_new_attempt(0, 2)
	var R: Dictionary = ref_plans(0, 2)
	_run_loop(R["loops"][0])
	_start_loop()
	_fresh_plans(R["loops"][1])
	var a: Actor = game.lives[0]
	var door := Level.center(Vector2i(18, 9))
	_until(func(): return game.tick > 120 and a.position.distance_to(door) < 5.2 * Level.TILE, 4000)
	_settle_visuals()


func _f_plate() -> void:
	_sim_frame()
	var a: Actor = game.lives[0]
	var e := _ease(lt * 60.0 / n_frames)
	var pos := W(20.9, 11.0, 0.55).lerp(W(20.2, 10.5, 0.6), e)
	cam_xf = _look_xf(pos, W(18.0, 7.8, 1.0).lerp(AP(a, 0.9), 0.35))
	cam_fov = 52.0



func _s_lockpick() -> void:
	_new_attempt(0, 2)
	var R: Dictionary = ref_plans(0, 2)
	_run_loop(R["loops"][0])
	_start_loop()
	var rob: Array = R["loops"][1][0]
	_fresh_plans([rob, []])
	# (the robber walks up to the safe; it is picked the moment it is in reach)
	var A0: Actor = game.lives[0]
	_until(func(): return game.level.locked_safe_near(A0) != null, 4000)
	_place(game.lives[1], Level.center(game.level.terminals[0]))
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	cam_mode = "game"
	game.third_person = false
	# face the safe being picked (the layout moved it since the first cut)
	var A: Actor = game.lives[0]
	var safe = game.level.locked_safe_near(A)
	S["yaw0"] = (Vector2(safe["pos"]) - A.position).angle() if safe != null else -PI / 2 + 0.4
	if safe == null:
		push_warning("lockpick: no locked safe in reach at %s" % A.cell())
	_look(S["yaw0"], 0.06)
	var lp := Lockpick.new()
	lp._zones = [0.62, 0.3, 0.71, 0.45]
	lp.pin = 0
	lp._new_pin()
	game.lockpick = lp
	S["pick"] = true
	S["pins_at"] = [0.5, 1.0, 1.5, 1.75]
	S["cracked"] = false


func _drive_pick() -> void:
	var lp: Lockpick = game.lockpick
	if lp.done:
		return
	var pins: Array = S["pins_at"]
	var next_t: float = pins[mini(lp.pin, pins.size() - 1)]
	var prev_t: float = 0.0 if lp.pin == 0 else float(pins[lp.pin - 1])
	# the needle sweeps across and passes through the sweet spot right on the beat
	var span := maxf(next_t - prev_t, 0.25)
	var u := clampf((lb - prev_t) / span, 0.0, 1.0)
	var from := 0.05 if lp.pin % 2 == 0 else 0.95
	var to_ := lp.zone + (0.18 if from < lp.zone else -0.18)
	lp.needle = clampf(lerpf(from, lp.zone, u) if u < 1.0 else lp.zone, 0.0, 1.0)
	if lb >= next_t:
		lp.needle = lp.zone
		lp.press()
		if lp.done:
			S["cracked"] = true
	lp.blind = false
	if to_ < 0.0:
		pass


func _f_lockpick() -> void:
	var N := Actor.NEUTRAL
	if S["cracked"] and not S.get("sent", false):
		S["sent"] = true
		game.sim_tick([N | Actor.CRACK, N])
	else:
		game.sim_tick([N, N])
	_look(float(S["yaw0"]) - 0.05 * _ease(lt * 60.0 / n_frames), 0.02)
	S["zoom"] = lerpf(1.0, 1.035, _ease(lt * 60.0 / n_frames))


func _s_guard() -> void:
	_new_attempt(2, 2)
	_start_loop()
	var N := Actor.NEUTRAL
	var lv: Level = game.level
	var A: Actor = game.lives[0]
	var B: Actor = game.lives[1]
	_put(B, Vector2i(2, 4))
	_put(A, Vector2i(14, 7))
	var g: Dictionary = lv.guards[0]
	lv.noises.append(Level.center(Vector2i(19, 7)))
	game.sim_tick([N, N])
	game.sim_tick([N, N])
	_until_state(g, Level.G_INVESTIGATE, 200, [N, N])
	_fresh_plans([[], []])
	S["g"] = g


func _f_guard() -> void:
	_sim_frame()
	var a: Actor = game.lives[0]
	var p := AP(a)
	_dolly(p + Vector3(-1.9, 1.35, 0.75), W(18.5, 7.2, 1.0), p + Vector3(-1.5, 1.25, 0.6), W(18.8, 7.1, 1.0), 50.0, 45.0)


func _s_cuffed() -> void:
	var lv: Level = game.level
	var g: Dictionary = lv.guards[0]
	var B: Actor = game.lives[1]
	var gp: Vector2 = g["pos"]
	var dir: Vector2 = (g["dir"] as Vector2).normalized()
	var bp := gp + dir * 2.4 * Level.TILE
	if lv.blocks_actor(Rect2(bp - Vector2(6, 6), Vector2(12, 12))):
		dir = (Level.center(Vector2i(22, 8)) - gp).normalized()
		bp = gp + dir * 2.4 * Level.TILE
	_place(B, bp)
	B.vel = Vector2.ZERO
	B.facing = -dir
	g["state"] = Level.G_LOOK
	g["timer"] = Level.LOOK_TICKS
	g["look0"] = dir.angle()
	g["dir"] = dir
	S["gp"] = gp
	S["bp"] = bp
	_fresh_plans([[], []])
	S["byaw"] = Actor.yaw_to_q((-dir).angle())


func _f_cuffed() -> void:
	var B: Actor = game.lives[1]
	var by: int = S["byaw"]
	_sim_frame(func():
		return [Actor.NEUTRAL, Actor.NEUTRAL & ~1023 | by])
	if lb >= 0.5 and not B.cuffed:
		game.level.cuff(B, "the guard")
	var gp: Vector3 = Heist3D.p3(S["gp"], 0.0)
	var bp: Vector3 = Heist3D.p3(S["bp"], 0.0)
	var mid := (gp + bp) * 0.5
	var side := (bp - gp).cross(Vector3.UP).normalized()
	var e := _ease(lt * 60.0 / n_frames)
	var pos := mid + side * lerpf(4.2, 3.6, e) + Vector3(0, lerpf(1.1, 0.9, e), 0)
	cam_xf = _look_xf(_safe_cam(mid + Vector3(0, 1.0, 0), pos), mid + Vector3(0, 0.75, 0))
	cam_fov = 50.0


func _s_rescue() -> void:
	var lv: Level = game.level
	var g: Dictionary = lv.guards[0]
	g["range"] = 0.0
	g["fov"] = 1.0
	var A: Actor = game.lives[0]
	var B: Actor = game.lives[1]
	var bc := B.cell()
	var best := bc
	var bd := 0.0
	for o in [Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 0), Vector2i(-1, 1), Vector2i(1, 1)]:
		var c: Vector2i = bc + o
		var pth := bfs_path(c, bc)
		if lv.tile_at(c) == Level.FLOOR and not lv.blocks_sight(c) and pth.size() > 0 and pth.size() <= 3:
			best = c
			break
	_put(A, best)
	var adj := bc + Vector2i(signi(best.x - bc.x), signi(best.y - bc.y))
	_fresh_plans([[{"walk": true}, adj], []])
	S["freed"] = false
	S["a0"] = AP(A)
	S["b0"] = AP(B)
	if bd > 0.0:
		pass


func _f_rescue() -> void:
	var B: Actor = game.lives[1]
	_sim_frame(func():
		var ins := _bot()
		if sts[0]["step"] >= 2:
			ins[0] = Actor.NEUTRAL & ~1023 | Actor.yaw_to_q((B.position - game.lives[0].position).angle())
			if lb >= 1.0 and not S["freed"]:
				ins[0] |= Actor.INTERACT
				S["freed"] = true
		ins[1] = Actor.NEUTRAL
		return ins)
	var a0: Vector3 = S["a0"]
	var b0: Vector3 = S["b0"]
	var dir := (a0 - b0).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var pos := b0 - dir * 1.6 + side * 1.5 + Vector3(0, 0.85, 0)
	var e := _ease(lt * 60.0 / n_frames)
	cam_xf = _look_xf(_safe_cam(b0 + Vector3(0, 0.8, 0), pos + side * 0.3 * e), b0.lerp(a0, 0.55) + Vector3(0, 0.65, 0))
	cam_fov = 50.0


# ------------------------------------------------------------------ THE GRAB AND THE ESCAPE (heist 1)

func _s_grab() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	prog.crew_fund = 2840
	prog.personal = 615
	prog.rep = 520
	prog.heat = 2
	game.run_cmd("loadout", Gear.encode([{"tools": Gear.T_HARNESS, "smoke": 1}, {}], 0, false, 2))
	prog.synced_code = Gear.encode([{"tools": Gear.T_HARNESS, "smoke": 1}, {}], 0, false, 2)
	# an older, slower best time on this board: the win card can say "New record!"
	prog.records[prog.record_key(0, 2)] = {"ticks": 60 * 160, "loops": 3, "haul": 900, "runs": 3, "crew": 2}
	_new_attempt(0, 2)
	var R: Dictionary = ref_plans(0, 2)
	_run_loop(R["loops"][0])
	_start_loop()
	var rob: Array = R["loops"][1][0]
	_fresh_plans([rob, []])
	S["use_i"] = rob.find({"use": 1})
	_until(func(): return sts[0]["step"] >= S["use_i"], 4000)
	_settle_visuals()


func _f_grab() -> void:
	var a: Actor = game.lives[0]
	_sim_frame(func():
		var ins := _bot()
		if sts[0]["step"] == S["use_i"] and lb < 2.0:
			ins[0] = Actor.NEUTRAL & ~1023 | Actor.yaw_to_q(-PI / 2)
		return ins)
	var e := _ease(lt * 60.0 / n_frames)
	cam_xf = _look_xf(W(15.7, 5.4, 0.5).lerp(W(16.1, 5.35, 0.55), e), AP(a, 0.75).lerp(W(18.8, 4.3, 0.75), 0.75))
	cam_fov = lerpf(54.0, 48.0, e)


func _s_police() -> void:
	cam_mode = "game"
	S["yaw"] = game.lives[0].facing.angle()
	_look(S["yaw"], -0.06)


func _f_police() -> void:
	_sim_frame()
	cam_mode = "game"
	var a: Actor = game.lives[0]
	if a.vel.length() > 0.2:
		S["yaw"] = lerp_angle(S["yaw"], a.vel.angle(), 0.12)
	_look(S["yaw"], -0.06)


## Runs faster or slower so the loot reaches the exit just before beat 119.6.
func _chase_speed(lo: float, hi: float) -> void:
	var a: Actor = game.lives[0]
	if not game.is_playing():
		return
	var exit: Vector2i = Vector2i(19, 13)
	var path := bfs_path(a.cell(), exit)
	var dist := 0.0
	var p := a.position
	for c in path:
		dist += p.distance_to(Level.center(c))
		p = Level.center(c)
	var v: float = Actor.RUN * game.level.speed_mult(a)
	var ticks := dist / maxf(v, 0.1) + 10.0
	var left := Sheet.beat_frame(119.4) - frame
	speed = clampf(ticks / maxf(left, 1.0), lo, hi)


func _f_run1() -> void:
	_chase_speed(1.0, 2.2)
	_sim_frame()
	var a: Actor = game.lives[0]
	var fwd := Vector3(a.facing.x, 0, a.facing.y)
	if a.vel.length() > 0.2:
		fwd = Vector3(a.vel.x, 0, a.vel.y).normalized()
	_follow(AP(a, 1.15) - fwd * 2.7, AP(a, 0.7) + fwd * 2.2, 58.0, 5.0)


func _f_run2() -> void:
	_chase_speed(1.0, 2.4)
	_sim_frame()
	var a: Actor = game.lives[0]
	var fwd := Vector3(a.facing.x, 0, a.facing.y)
	if a.vel.length() > 0.2:
		fwd = Vector3(a.vel.x, 0, a.vel.y).normalized()
	var side := fwd.cross(Vector3.UP)
	_follow(AP(a, 0.75) + fwd * 3.1 + side * 0.9, AP(a, 0.7), 56.0, 4.0)


func _f_run3() -> void:
	_chase_speed(1.0, 2.6)
	_sim_frame()
	var a: Actor = game.lives[0]
	var e := _ease(lt * 60.0 / n_frames)
	cam_xf = _look_xf(W(17.2, 14.55, 0.6).lerp(W(17.6, 14.45, 0.75), e), AP(a, 0.7).lerp(W(20.0, 13.0, 0.7), 0.25))
	cam_fov = 54.0


func _s_escaped() -> void:
	var cap := 0
	while game.is_playing() and cap < 1500:
		cap += 1
		game.sim_tick(_bot())
	print("  escaped: ", game.state_name(), " ", game.message)
	S["c"] = AP(game.lives[0])


func _f_escaped() -> void:
	game.prog.payout_ui.visible = false
	var c: Vector3 = S["c"]
	var ang := lerpf(2.2, 1.5, _ease(lt * 60.0 / n_frames))
	var pos := c + Vector3(cos(ang) * 3.0, 1.1, sin(ang) * 3.0)
	cam_xf = _look_xf(_safe_cam(c + Vector3(0, 0.8, 0), pos), c + Vector3(0, 0.7, 0))
	cam_fov = 50.0


# ------------------------------------------------------------------ HIDEOUT

func _s_payout() -> void:
	var prog: Progression = game.prog
	if prog.last_payout.is_empty():
		push_warning("payout: no natural payout; replaying the heist in test mode")
		game.test_mode = true
		_new_attempt(0, 2)
		var R: Dictionary = ref_plans(0, 2)
		game.start_turn()
		_play(R["loops"][0])
		game.start_turn()
		_play(R["loops"][1])
		game.test_mode = false
	prog.payout_ui.show_receipt()
	S["c"] = AP(game.lives[0])


func _f_payout() -> void:
	game.prog.payout_ui.visible = true
	game.prog.payout_ui._t0 = Gfx.now() - lt * 1.4
	_f_escaped_cam()
	S["zoom"] = lerpf(1.0, 1.04, _ease(lt * 60.0 / n_frames))


func _f_escaped_cam() -> void:
	var c: Vector3 = S["c"]
	var ang := lerpf(1.5, 1.1, _ease(lt * 60.0 / n_frames))
	cam_xf = _look_xf(_safe_cam(c + Vector3(0, 0.8, 0), c + Vector3(cos(ang) * 3.2, 1.2, sin(ang) * 3.2)), c + Vector3(0, 0.7, 0))
	cam_fov = 50.0


func _demo_wallet(prog: Progression) -> void:
	prog.reset_state()
	prog.crew_fund = 2840
	prog.personal = 1340
	prog.rep = 760
	prog.heat = 2
	prog.owned = {"tension_wrench": true, "carry_harness": true}
	prog.stock = {"smoke_charge": 3, "door_wedge": 2, "extra_loop_cell": 1}
	prog.loadout["seats"][0] = {"tools": ["tension_wrench", "carry_harness"], "kit": [["", 0], ["", 0], ["", 0]]}
	prog.loadout["seats"][1] = {"tools": ["carry_harness"], "kit": [["", 0], ["", 0], ["", 0]]}
	prog.loadout["cell"] = true
	prog.clears = {"0": 2, "1": 1}


func _s_armory() -> void:
	cam_mode = "none"
	var prog: Progression = game.prog
	_demo_wallet(prog)
	game.set_players(2)
	game.load_level(0)
	game.state = game.State.TITLE
	prog.hideout.open(2)
	prog.hideout.sel[2] = 0


func _f_armory() -> void:
	var h = game.prog.hideout
	h.visible = true
	h._t0 = Gfx.now() - lt * 1.4
	h.sel[2] = clampi(int(floor(lb)), 0, 3)


func _s_wardrobe() -> void:
	cam_mode = "none"
	var prog: Progression = game.prog
	prog.reset_state()
	prog.crew_fund = 2840
	prog.personal = 1340
	prog.rep = 760
	prog.wardrobe = {"cat_beanie": true, "domino": true, "dots": true, "mitt_lemon": true, "jetpack": true, "trail_rose": true,
		"headphones": true, "visor": true, "duffel": true, "beret": true, "bandana": true, "camo": true}
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	var h = prog.hideout
	h.open(6)
	h.lounge.wslot = 0
	h.sel[6] = Cosmetics.SLOTS.size() + 8
	S["outfits"] = [
		{"hat": "cat_beanie", "mask": "domino", "body": "dots", "mitt": "mitt_lemon", "back": "jetpack", "trail": "trail_rose"},
		{"hat": "beret", "mask": "domino", "body": "camo", "mitt": "mitt_lemon", "back": "duffel", "trail": "trail_rose"},
		{"hat": "headphones", "mask": "visor", "body": "dots", "mitt": "mitt_lemon", "back": "jetpack", "trail": "trail_rose"},
		{"hat": "bandana", "mask": "domino", "body": "camo", "mitt": "mitt_lemon", "back": "duffel", "trail": "trail_rose"},
	]
	S["k"] = -1


func _f_wardrobe() -> void:
	var prog: Progression = game.prog
	var h = prog.hideout
	h.visible = true
	h._t0 = Gfx.now() - lt * 1.4
	var k := clampi(int(floor(lb)), 0, 3)
	if k != S["k"]:
		S["k"] = k
		prog.outfit = Cosmetics.sanitize(S["outfits"][k], prog.wardrobe)
	h.lounge.preview_yaw = PI - 0.75 + lt * 0.55


# ------------------------------------------------------------------ THE CREW

func _s_players4() -> void:
	game.prog.hideout.visible = false
	game.prog.hideout.lounge.preview_yaw = NAN
	game.prog.reset_state()
	# loop 1: the 4-crew holds the wheel; loop 2: all four again, their four echoes crowding in beside them
	_wheel_crew(4, 1)
	# the crew keeps the hats from the hideout (their echoes wear them too). Set after the level
	# loads: load_level's Progression.begin_attempt -> refresh_outfits() rebuilds seat_outfits from
	# the save (offline: only seat A, in the default look), which is why setting it first did nothing.
	# The figures are built on the next drawn frame (Heist3D._update_characters), so they wear these.
	Cosmetics.seat_outfits = {"A": _outfit("A"), "B": _outfit("B"), "C": _outfit("C"), "D": _outfit("D")}
	var wh: Dictionary = game.level.wheels[0]
	var hub := Level.center(wh["cell"])
	var sp: Array = wh["spokes"]
	for k in 4:
		var c: Vector2i = sp[k]
		var g: Actor = game.ghosts[k]
		var out := (Level.center(c) - hub).rotated(PI / 4.0) * 1.45
		_place(g, hub + out)
		g.facing = (hub - g.position).normalized()
	S["walk_in"] = true
	_hold_wheel_setup()


func _f_players4() -> void:
	_wheel_frame(3.1)
	_wheel_cam(1.2, 1.95, 4.3, 4.6, 2.15, 56.0, 52.0)


func _s_solo() -> void:
	# one player, three loops of echoes: everyone on the wheel is you
	_wheel_crew(1, 3)
	var wh: Dictionary = game.level.wheels[0]
	var hub := Level.center(wh["cell"])
	var sp: Array = wh["spokes"]
	for k in 3:
		_place(game.ghosts[k], Level.center(sp[k]))
		game.ghosts[k].facing = (hub - Level.center(sp[k])).normalized()
	S["walk_in"] = false
	_hold_wheel_setup()


func _f_solo() -> void:
	_wheel_frame(3.1)
	_wheel_cam(2.35, 1.7, 4.0, 4.6, 2.1, 54.0, 50.0)


## n players, `loops` recorded loops of everyone holding the wheel's spokes, then a fresh loop with
## the lives back on the spokes (a step out, walking in) and the echoes replaying their holds.
func _wheel_crew(n: int, loops: int) -> void:
	_new_attempt(H4, n)
	var wh: Dictionary = game.level.wheels[0]
	var sp: Array = wh["spokes"]
	var hub := Level.center(wh["cell"])
	for loop in loops:
		_start_loop()
		_blind_guards()
		var ins: Array = []
		for i in n:
			var c: Vector2i = sp[(i + loop) % sp.size()]
			_put(game.lives[i], c)
			var d := hub - Level.center(c)
			game.lives[i].facing = d.normalized()
			ins.append(Actor.NEUTRAL & ~1023 | Actor.yaw_to_q(d.angle()) | Actor.USE_HELD)
		for t in 420:
			if not game.is_playing():
				break
			game.sim_tick(ins)
		_close_loop()
		if game.state_name() == "BRIEFING" or game.state_name() == "REWIND":
			while game.state_name() == "REWIND":
				game._rewind_step()
	_start_loop()
	_blind_guards()
	var off := 4 - n if n < 4 else 0
	for i in n:
		var c: Vector2i = sp[(i + off) % sp.size()]
		var d := (hub - Level.center(c)).normalized()
		_place(game.lives[i], Level.center(c) - d * 18.0)
		game.lives[i].facing = d


## Staged shots only: the guards keep their rounds but see nothing (no stray cuffs in a showcase).
func _blind_guards() -> void:
	for g in game.level.guards:
		g["range"] = 0.0


func _hold_wheel_setup() -> void:
	_fresh_plans([])
	S["hold_at"] = -1.0
	_settle_visuals()


## Lives step onto their spokes and hold; the wheel's last turn lands on beat `land` of the shot.
func _wheel_frame(land: float) -> void:
	var wh: Dictionary = game.level.wheels[0]
	var hub := Level.center(wh["cell"])
	var ins: Array = []
	for a in game.lives:
		var d: Vector2 = hub - (a as Actor).position
		var q := Actor.yaw_to_q(d.angle())
		if d.length() > 28.0 and lb < 1.5:
			ins.append(Actor.encode(1, 0, q, false, false, false) | Actor.USE_HELD)
		else:
			ins.append(Actor.NEUTRAL & ~1023 | q | Actor.USE_HELD)
	if wh["holders"] >= wh["need"] and S["hold_at"] < 0.0:
		S["hold_at"] = lb
	if S["hold_at"] >= 0.0 and not wh["done"]:
		var left_f := maxf((land - lb) * Sheet.BEAT_F, 1.0)
		var per := 4.0 + maxi(0, int(wh["holders"]) - int(wh["need"]))
		speed = clampf(float(int(wh["total"]) - int(wh["progress"])) / per / left_f, 0.5, 6.0)
	else:
		speed = 1.0
	_sim_frame(func(): return ins)


## A low orbit round the wheel hub: angle a0 -> a1 (radians, 0 = east, -PI/2 = north), an ellipse
## rx x rz metres, height h.
func _wheel_cam(a0: float, a1: float, rx: float, rz: float, h: float, fov0: float, fov1: float) -> void:
	var hub := Heist3D.c3(game.level.wheels[0]["cell"], 0.0)
	var e := _ease(lt * 60.0 / n_frames)
	var a := lerpf(a0, a1, e)
	var want := hub + Vector3(cos(a) * rx, h, -sin(a) * rz)
	cam_xf = _look_xf(_safe_cam(hub + Vector3(0, 0.9, 0), want), hub + Vector3(0, 0.35, 0))
	cam_fov = lerpf(fov0, fov1, e)


# ------------------------------------------------------------------ PINGS AND ECHO NOTES (heist 4, loop 2)

func _s_notes() -> void:
	_new_attempt(H4, 2)
	var P: Dictionary = h4_plans()
	_run_loop([P["a1"], P["b1"]], 60 * 12)
	_start_loop()
	_fresh_plans([[{"walk": true}, {"go": Vector2i(8, 6)}], [{"walk": true}, {"go": Vector2i(7, 4)}, {"go": Vector2i(9, 4)}]])
	# A's note from loop 1 ("Wait here") stands where the crew walks out; it bounces at its moment
	var fx: EchoMarks = game.heist.echo_fx
	if fx != null:
		fx.add_note("A", Level.center(Vector2i(8, 5)), EchoMarks.NOTE_TAP, 1, 70, true)
	_sim(36)
	_settle_visuals()
	S["pinged"] = false


func _f_notes() -> void:
	_sim_frame(func():
		var ins := _bot()
		if lb >= 1.5 and not S["pinged"]:
			S["pinged"] = true
			ins[1] |= Actor.ping_bits(Actor.PING_DANGER)
		return ins)
	var c := _crowd(3.5)
	_follow(_safe_cam(c + Vector3(0, 0.8, 0), c + Vector3(-1.2, 1.25, 4.6)), c + Vector3(0, 0.6, 0), 50.0, 2.5)


# ------------------------------------------------------------------ HEIST TWISTS (dealt jobs)

## A dealt job whose layout really takes this twist (as daily_twist_test.gd finds one): [tier, full seed].
func _twist_job(tw: int) -> Array:
	for t in [2, 3]:
		for i in 40:
			var sd := (4242 + i * 7919 + tw * 131) & LevelGen.SEED_MASK
			var d := LevelGen.generate(t, Twists.with_twist(sd, tw), 2)
			if int(d.get("twist", {}).get("id", 0)) == tw:
				return [t, Twists.with_twist(sd, tw)]
	return []


func _load_twist(tw: int) -> void:
	var f := _twist_job(tw)
	if f.is_empty():
		push_warning("twist %d: no layout takes it" % tw)
		return
	game.deal_solves = false
	game.variant_override = {}
	game.set_players(2)
	for k in ["laser", "camera", "keypad"]:
		game.prog.coach_seen["sight_" + k] = true
	game.run_cmd("level", (LevelGen.JOB0 + int(f[0])) | (int(f[1]) << 8))
	_yaw.clear()
	_start_loop()
	_fresh_plans([[], []])
	if int(game.level.twist.get("id", 0)) != tw:
		push_warning("twist %d: the level has %s" % [tw, str(game.level.twist)])


## The crew stands still until the level clock reaches `t`.
func _idle_to(t: int) -> void:
	var cap := 0
	while game.is_playing() and game.level.tick < t and cap < 20000:
		cap += 1
		var ins: Array = []
		for l in game.lives:
			ins.append(Actor.NEUTRAL)
		game.sim_tick(ins)
	if not game.is_playing():
		push_warning("%s: the loop ended while idling (%s)" % [sh["id"], game.state_name()])


## A walk of `d` steps out from c0 (cells, c0 first), on the first breadth-first branch that long.
func _walk_from(c0: Vector2i, d: int) -> Array:
	var lv: Level = game.level
	var prev := {c0: c0}
	var dist := {c0: 0}
	var q: Array = [c0]
	var end := c0
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if dist[c] > dist[end]:
			end = c
		if dist[c] >= d:
			break
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + o
			if dist.has(n) or lv.tile_at(n) != Level.FLOOR or lv._solid.has(n):
				continue
			dist[n] = dist[c] + 1
			prev[n] = c
			q.append(n)
	var out: Array = [end]
	while out[0] != c0:
		out.push_front(prev[out[0]])
	return out


## Floor cells exactly `d` steps from c0 (breadth first, the order is fixed).
func _cells_at(c0: Vector2i, d: int) -> Array:
	var lv: Level = game.level
	var dist := {c0: 0}
	var q: Array = [c0]
	var out: Array = []
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if dist[c] == d:
			out.append(c)
			continue
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + o
			if dist.has(n) or lv.tile_at(n) != Level.FLOOR or lv._solid.has(n) or lv._closed(n):
				continue
			dist[n] = dist[c] + 1
			q.append(n)
	return out


## A high three-quarter view (ceiling off) that eases after a point.
func _doll_follow(at: Vector3, yaw: float, d: float, h: float, fov := 46.0, k := 3.0) -> void:
	ceiling = false
	var want := at + Vector3(sin(yaw) * d, h, cos(yaw) * d)
	if not _cf_init:
		_cf_pos = want
		_cf_look = at
		_cf_init = true
	var a := 1.0 - exp(-k / 60.0)
	_cf_pos = _cf_pos.lerp(want, a)
	_cf_look = _cf_look.lerp(at, a)
	cam_xf = _look_xf(_cf_pos, _cf_look)
	cam_fov = fov


func _s_tw_pup() -> void:
	_load_twist(Twists.DOG)
	var lv: Level = game.level
	_blind_guards()                  # (a showcase: the pup only follows its nose)
	_idle_to(60 * 15)                # (past the first loop's controls bar)
	var pi := int(lv.twist.get("guard", 0))
	var pup: Dictionary = lv.guards[pi]
	var c0 := Level.cell_of(pup["pos"])
	var path := _walk_from(c0, 9)
	var goal: Vector2i = path[path.size() - 1]
	var A: Actor = game.lives[0]
	var start: Vector2i = path[mini(1, path.size() - 1)]
	_put(A, start)
	# A has just walked past: a fresh trail from the pup's nose to A's heels
	lv.scent_live[c0] = lv.tick
	lv.scent_live[start] = lv.tick + 1
	_put(game.lives[1], Level.cell_of(lv.spawns["B"]))
	_fresh_plans([[{"walk": true}, {"go": goal}], []])
	S["pi"] = pi
	S["yaw"] = (Heist3D.c3(goal, 0.0) - Heist3D.c3(c0, 0.0)).signed_angle_to(Vector3.FORWARD, Vector3.UP) + 2.2
	_settle_visuals()


func _f_tw_pup() -> void:
	_sim_frame()
	var pup: Dictionary = game.level.guards[int(S["pi"])]
	var at := Heist3D.p3(pup["pos"], 0.0).lerp(AP(game.lives[0]), 0.45)
	_doll_follow(at, float(S["yaw"]), 2.6, 6.4, 46.0, 4.0)


func _s_tw_power() -> void:
	_load_twist(Twists.POWER)
	var lv: Level = game.level
	_idle_to(int(lv.twist["from"]) - 32)        # the lights go out on beat 1
	var g: Dictionary = lv.guards[0]
	S["at"] = Heist3D.p3(g["pos"], 0.0)


func _f_tw_power() -> void:
	_sim_frame()
	var g: Dictionary = game.level.guards[0]
	var at: Vector3 = (S["at"] as Vector3).lerp(Heist3D.p3(g["pos"], 0.0), 0.6)
	_doll_follow(at, 0.7 - lt * 0.08, 4.0, 4.6, 48.0, 2.0)


func _s_tw_move() -> void:
	_load_twist(Twists.MOVE)
	var lv: Level = game.level
	_idle_to(int(lv.twist["at"]) - 32)          # it starts rolling on beat 1
	var loot: Array = lv.items.filter(func(it): return it["kind"] == "loot")
	var p0: Vector2 = loot[0]["pos"] if not loot.is_empty() else Level.center(Vector2i(int(lv.twist["to"][0]), int(lv.twist["to"][1])))
	var p1 := Level.center(Vector2i(int(lv.twist["to"][0]), int(lv.twist["to"][1])))
	S["mid"] = Heist3D.p3(p0.lerp(p1, 0.5), 0.0)
	S["yaw"] = (Heist3D.p3(p1, 0.0) - Heist3D.p3(p0, 0.0)).signed_angle_to(Vector3.FORWARD, Vector3.UP) + PI / 2.0


func _f_tw_move() -> void:
	_sim_frame()
	ceiling = false
	var e := _ease(lt * 60.0 / n_frames)
	var c: Vector3 = S["mid"]
	var y: float = S["yaw"] + lerpf(-0.12, 0.12, e)
	cam_xf = _look_xf(c + Vector3(sin(y) * lerpf(5.2, 4.4, e), lerpf(6.2, 5.4, e), cos(y) * lerpf(5.2, 4.4, e)), c)
	cam_fov = 46.0


func _s_tw_bonus() -> void:
	_load_twist(Twists.BONUS)
	var lv: Level = game.level
	_blind_guards()
	var dc := Vector2i(int(lv.twist["door"][0]), int(lv.twist["door"][1]))
	var room: Array = lv.twist["room"]
	var rc := Vector2i(int(room[0]), int(room[1]))
	# A waits outside the side room's door; it opens on beat 1 and A walks in
	var outside := dc + (dc - rc).sign()
	if lv.tile_at(outside) != Level.FLOOR:
		outside = dc + Vector2i(signi(dc.x - rc.x), 0) if dc.x != rc.x else dc + Vector2i(0, signi(dc.y - rc.y))
	_idle_to(int(lv.twist["from"]) - 32)
	_put(game.lives[0], outside)
	game.lives[0].facing = Vector2(rc - outside).normalized()
	_fresh_plans([[{"walk": true}, {"wait": 40}, dc, rc], []])
	S["at"] = Heist3D.c3(dc, 0.0).lerp(Heist3D.c3(rc, 0.0), 0.4)
	S["yaw"] = (Heist3D.c3(rc, 0.0) - Heist3D.c3(outside, 0.0)).signed_angle_to(Vector3.FORWARD, Vector3.UP) + PI + 0.6
	_settle_visuals()


func _f_tw_bonus() -> void:
	_sim_frame()
	var e := _ease(lt * 60.0 / n_frames)
	ceiling = false
	var c: Vector3 = S["at"]
	var y: float = S["yaw"]
	var d := lerpf(5.0, 4.2, e)
	cam_xf = _look_xf(c + Vector3(sin(y) * d, lerpf(5.6, 4.9, e), cos(y) * d), c + Vector3(0, 0.4, 0))
	cam_fov = 46.0


# ------------------------------------------------------------------ THE FAIL RECAP (heist 3, solo)

func _s_recap() -> void:
	_new_attempt(2, 1)
	_start_loop()
	var lv: Level = game.level
	var A: Actor = game.lives[0]
	var g: Dictionary = lv.guards[0]
	var gp: Vector2 = g["pos"]
	var dir: Vector2 = (g["dir"] as Vector2).normalized()
	var ap := gp + dir * 2.6 * Level.TILE
	if lv.blocks_actor(Rect2(ap - Vector2(6, 6), Vector2(12, 12))):
		ap = gp - dir * 2.6 * Level.TILE
	_place(A, ap)
	A.facing = -dir
	_fresh_plans([[]])
	# spotted, cuffed with nobody to free them, then the police: the loop is lost
	var cap := 0
	while game.is_playing() and cap < 6000:
		cap += 1
		game.sim_tick([Actor.NEUTRAL])
	if game.state_name() != "FAILED":
		push_warning("recap: state %s" % game.state_name())
	S["gp"] = Heist3D.p3(g["pos"], 0.0)
	S["ap"] = AP(A)


func _f_recap() -> void:
	# the fail card, already in (the caught beat played before the cut)
	game.fx_spotted_at = Gfx.now() - 1.4 - lt
	game.fx_card_at = Gfx.now() - 0.35 - lt
	var gp: Vector3 = S["gp"]
	var ap: Vector3 = S["ap"]
	var mid := (gp + ap) * 0.5
	var side := (ap - gp).cross(Vector3.UP).normalized()
	var e := _ease(lt * 60.0 / n_frames)
	var pos := mid + side * lerpf(4.6, 4.0, e) + Vector3(0, lerpf(1.6, 1.3, e), 0)
	cam_xf = _look_xf(_safe_cam(mid + Vector3(0, 1.0, 0), pos), mid + Vector3(0, 0.6, 0))
	cam_fov = 52.0
	S["zoom"] = lerpf(1.0, 1.03, e)


# ------------------------------------------------------------------ RESULTS (the escape's win card)

func _s_results() -> void:
	S["c"] = AP(game.lives[0])
	if game.state_name() != "WON":
		push_warning("results: state %s" % game.state_name())


func _f_results() -> void:
	game.prog.payout_ui.visible = false
	# the card is in; its stars pop on the beat, then "New record!"
	game.fx_card_at = Gfx.now() - (0.9 + lt * 1.15)
	_f_escaped_cam()


# ------------------------------------------------------------------ THE DAILY JOB (the hideout's Jobs board)

## A day whose Daily Job deals the guard pup (the twist shown a shot earlier). A fixed past
## date, so the board never says how long is left.
func _daily_day() -> int:
	for d in range(20810, 20860):
		if Modes.daily_twist(d) == Twists.DOG:
			return d
	return 20810


func _s_daily() -> void:
	cam_mode = "none"
	var prog: Progression = game.prog
	_demo_wallet(prog)
	var md: Modes = game.modes
	var day := _daily_day()
	md.day_override = day
	md.streak = {}
	for d in [day - 3, day - 2, day - 1, day]:
		md._streak_clear(d)
	md.boards.erase(md.board_key(Modes.DAILY, day))
	for r in [[6420, 3310, 2, 2150, "S", 3, 2], [5180, 3790, 2, 1840, "A", 2, 3], [4460, 4420, 3, 1600, "B", 2, 1]]:
		md._record(Modes.DAILY, {"score": r[0], "ticks": r[1], "loops": r[2], "loot": r[3], "stealth": r[4], "crew": r[5],
			"stars": r[6], "day": day})
	game.set_players(2)
	game.load_level(0)
	game.state = game.State.TITLE
	prog.hideout.open(HideoutBoard.T_JOBS)
	if prog.hideout.board != null:
		prog.hideout.board.focus_mode = Modes.DAILY
		prog.hideout.board.row = 1


func _f_daily() -> void:
	var h = game.prog.hideout
	h.visible = true
	h._t0 = Gfx.now() - 0.6 - lt * 1.4


# ------------------------------------------------------------------ THE HIDEOUT LOBBY (trophies, hats, the ready mat)

const LR := preload("res://scripts/lobby_ready.gd")
const HideoutBoard := preload("res://scripts/hideout_ui.gd")
const HATS := {"A": "hat_crown", "B": "hat_propeller", "C": "hat_top", "D": "hat_halo"}
var _lobby_up := false


func _outfit(seat: String) -> Dictionary:
	var o: Dictionary = Cosmetics.DEFAULT.duplicate()
	o["hat"] = HATS.get(seat, o["hat"])
	return o


## A pretend room on this PC: we host seat A; B, C and D are "here" (peer 1: nothing is ever
## sent, and there is no room code, so no code or address shows anywhere).
func _s_lobby() -> void:
	cam_mode = "none"
	var prog: Progression = game.prog
	prog.reset_state()
	for t in Trophies.ids():
		prog.trophies[t] = true
	prog.outfit = _outfit("A")
	var hw: HideoutWorld = game.hideout_world
	hw.force = true
	hw.visited = true
	GameSettings.inst().set_value("hideout_mode", 0, false)
	var net = game.net
	net.active = true
	net.is_host = true
	net.local_idx = 0
	net.transport = "webrtc"
	if game.online_ui != null:
		game.online_ui.room = ""
	net.seat_peer = [1, 1, 1, 1, 0, 0]
	net.seat_name = ["Ace", "Bo", "Cy", "Di", "", ""]
	net.seat_ready = [false, false, false, false, false, false]
	for s in 4:
		net.seat_style[s] = _outfit(Gfx.SEATS[s])
	prog.refresh_outfits()
	game.set_players(4)
	game.state = game.State.LOBBY
	game.players = net.occupied()
	hw._ensure_built()                 # (built up front: no load curtain over the shot)
	hw.pos = Vector2(10.3, 9.85)
	hw.yaw = PI
	hw.pitch = -0.15
	hw.vel = Vector2.ZERO
	hw.enter()
	hw.room.refresh(prog, game)
	hw._me_key = ""
	_lobby_up = true
	S["paths"] = {
		1: [[0.0, Vector2(8.3, 6.1)], [1.4, Vector2(9.6, 6.9)], [2.4, Vector2(9.1, 7.6)], [3.9, LR.MAT + Vector2(0.42, 0.12)]],
		2: [[0.0, Vector2(12.6, 6.6)], [1.8, Vector2(12.1, 7.4)], [3.0, Vector2(12.4, 8.6)], [4.4, LR.MAT + Vector2(0.05, -0.46)]],
		3: [[0.0, Vector2(7.7, 8.9)], [2.2, Vector2(8.6, 9.1)], [4.3, LR.MAT + Vector2(-0.02, 0.5)]],
	}
	S["me"] = [[0.0, Vector2(10.3, 9.85)], [2.7, Vector2(10.3, 9.85)], [3.5, LR.MAT + Vector2(-0.4, 0.06)]]
	S["emotes"] = {1: [[1.6, 8]], 2: [[2.6, 2]], 3: [[3.0, 1]]}
	S["em_done"] = {}


## Piecewise-linear [beat, point] keys, eased between keys.
func _path_at(keys: Array, b: float) -> Vector2:
	if b <= float(keys[0][0]):
		return keys[0][1]
	for k in range(1, keys.size()):
		if b <= float(keys[k][0]):
			var a: float = keys[k - 1][0]
			var u := (b - a) / maxf(float(keys[k][0]) - a, 0.001)
			u = u * u * (3.0 - 2.0 * u)
			return (keys[k - 1][1] as Vector2).lerp(keys[k][1], u)
	return keys[keys.size() - 1][1]


func _f_lobby() -> void:
	var hw: HideoutWorld = game.hideout_world
	var net = game.net
	var dt := 1.0 / 60.0
	# you: at the shelf (its card up), then over to the mat
	var me_keys: Array = S["me"]
	var p := _path_at(me_keys, lb)
	var nxt := _path_at(me_keys, lb + dt * Sheet.BPM / 60.0)
	if nxt.distance_to(p) > 0.0005:
		hw.vel = (nxt - p) * 60.0 * 1.6
		hw.yaw = lerp_angle(hw.yaw, atan2(-(nxt - p).x, -(nxt - p).y), 0.25)
	else:
		hw.vel = Vector2.ZERO
	hw.pos = p
	# the crew runs about, then onto the mat (ready when they reach it)
	var paths: Dictionary = S["paths"]
	for s in paths:
		var keys: Array = paths[s]
		var q := _path_at(keys, lb)
		var q2 := _path_at(keys, lb + 0.05)
		var yaw := atan2(-(q2 - q).x, -(q2 - q).y) if q2.distance_to(q) > 0.0005 else PI
		var tag := 0
		for em in S["emotes"].get(s, []):
			if lb >= float(em[0]):
				tag = int(em[1])
		hw._net_in[s] = PackedFloat32Array([1.0, q.x, q.y, yaw, 1.0 if q2.distance_to(q) > 0.0005 else 0.0, float(tag)])
		if lb >= float(keys[keys.size() - 1][0]) - 0.05:
			net.seat_ready[s] = true
	if lb >= 3.6 and not S["em_done"].has("me"):
		S["em_done"]["me"] = true
		hw.play_emote(1)             # a twirl on the mat
	# the camera: over your shoulder at the shelf, then back to take in the mat and the crew
	var a0 := _look_xf(Vector3(9.75, 1.55, 8.55), Vector3(10.35, 0.95, 10.75))
	var a1 := _look_xf(Vector3(9.95, 1.5, 8.85), Vector3(10.35, 0.95, 10.75))
	var b0 := _look_xf(Vector3(10.6, 2.15, 5.7), Vector3(10.85, 0.62, 8.5))
	var b1 := _look_xf(Vector3(10.8, 2.0, 6.0), Vector3(10.9, 0.62, 8.45))
	if lb < 2.6:
		hw.shot_cam = a0.interpolate_with(a1, _ease(lb / 2.6))
	elif lb < 4.2:
		hw.shot_cam = a1.interpolate_with(b0, _ease((lb - 2.6) / 1.6))
	else:
		hw.shot_cam = b0.interpolate_with(b1, _ease((lb - 4.2) / 1.8))


func _end_lobby() -> void:
	if not _lobby_up:
		return
	_lobby_up = false
	var hw: HideoutWorld = game.hideout_world
	hw.shot_cam = null
	hw._net_in.clear()
	hw.leave()
	hw._clear_peers()
	hw.force = false
	if hw.lobby != null:
		hw.lobby._reset()
	game.net.leave()
	game.state = game.State.TITLE


# ------------------------------------------------------------------ THE PHONE (two passes)

## Phone pass: heist 1, loop 2, as a phone player sees it (first person, the compact HUD and
## the on-screen controls), with a thumb on the move stick.
func _s_phone_game() -> void:
	# the stretch of loop 2 where A walks the longest: the thumb pushes the stick the whole shot
	var start := _phone_walk_start()
	_phone_setup()
	_sim(start)
	_settle_visuals()
	cam_mode = "game"
	game.third_person = false
	S["yaw"] = game.lives[0].facing.angle()
	S["push"] = 0.7
	S["dang"] = 0.0
	_look(S["yaw"], -0.08)


func _phone_setup() -> void:
	game.prog.reset_state()
	_new_attempt(0, 2)
	var R: Dictionary = ref_plans(0, 2)
	_run_loop(R["loops"][0])
	_start_loop()
	_fresh_plans(R["loops"][1])


## The first tick of loop 2 (after 5 s) from which A walks through the whole shot (stops under
## 0.1 s allowed), found on a dry run of the same deterministic loop; else the longest walk.
func _phone_walk_start() -> int:
	_phone_setup()
	var need := n_frames + 12
	var mv: Array = []
	for t in 60 * 30:
		if not game.is_playing():
			break
		_sim(1)
		mv.append(game.lives[0].vel.length() > 0.2)
	var best := 60 * 7
	var best_run := 0
	var t := 300      # (5 s in: past the loop's opening tip card)
	while t < mv.size():
		if not mv[t]:
			t += 1
			continue
		var e := t
		var gap := 0
		while e < mv.size() and gap <= 6:
			gap = 0 if mv[e] else gap + 1
			e += 1
		var run := e - gap - t
		if run > best_run:
			best_run = run
			best = t
		if run >= need:
			break
		t = e
	print("phone: A walks from tick %d for %d ticks (the shot is %d frames)" % [best, best_run, n_frames])
	return best


func _f_phone_game() -> void:
	_sim_frame()
	cam_mode = "game"
	var a: Actor = game.lives[0]
	var moving := a.vel.length() > 0.2
	if moving:
		S["yaw"] = lerp_angle(S["yaw"], a.vel.angle(), 0.12)
		S["dang"] = wrapf(a.vel.angle() - S["yaw"], -PI, PI)     # (the walk against the view: a turn leans the knob)
	_look(S["yaw"], -0.08)
	# the thumb: it rests on the knob and eases (a thumb never snaps); pushed while A walks, in
	# the direction A walks as the view sees it
	S["push"] = lerpf(S["push"], 0.72 if moving else 0.1, 0.12)
	var tc = game.touch_ui
	if tc != null:
		var st: Array = TouchLayout.stick(Vector2(tc._W(), tc._H()), tc._opts(), Touch.insets())
		var home: Vector2 = st[0]
		var R: float = st[1]
		var ang: float = S["dang"] * 0.8 + sin(lt * 1.7) * 0.06
		var dir := Vector2(sin(ang), -cos(ang))
		tc._fingers = {0: {"kind": "stick", "c": home, "p": home + dir * R * S["push"]}}


## Main pass: the phone pass's frame for this frame.
func _s_phone() -> void:
	cam_mode = "none"
	if _phone_off < 0:
		var op := WORK + "phone_offset.txt"
		_phone_off = int(FileAccess.get_file_as_string(op)) if FileAccess.file_exists(op) else 0
		if not FileAccess.file_exists(op):
			push_warning("phone: no phone pass in %s (render.ps1 renders it first)" % PHONE_DIR)


func _f_phone() -> void:
	var idx := _phone_off + int(round(lt * 60.0))
	var img := Image.load_from_file(ProjectSettings.globalize_path(PHONE_DIR + "phone%08d.png" % idx))
	if img == null or img.is_empty():
		return
	if _phone_tex == null or Vector2i(_phone_tex.get_size()) != img.get_size():
		_phone_tex = ImageTexture.create_from_image(img)
	else:
		_phone_tex.update(img)


## A rounded rectangle as a polygon (for the textured screen).
func _rrect_pts(r: Rect2, rad: float, steps := 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cs := [[r.end.x - rad, r.position.y + rad, -PI / 2.0], [r.end.x - rad, r.end.y - rad, 0.0],
		[r.position.x + rad, r.end.y - rad, PI / 2.0], [r.position.x + rad, r.position.y + rad, PI]]
	for c in cs:
		for i in steps + 1:
			var a: float = float(c[2]) + PI / 2.0 * i / steps
			pts.append(Vector2(c[0], c[1]) + Vector2(cos(a), sin(a)) * rad)
	return pts


## The phone shot's art: night backdrop with the title's echo rings, and a plain phone (a
## rounded slab, a camera dot, two side keys: no real device) with the phone pass on its screen.
func _draw_phone() -> void:
	ci.draw_rect(Rect2(0, 0, UW, UH), Color(0.012, 0.016, 0.028))
	var c := Vector2(UW * 0.5, UH * 0.5 - 44.0)
	for i in 10:
		var k := float(i) / 10.0
		ci.draw_circle(c, 560.0 * (1.0 - k), Color(0.04, 0.07, 0.12, 0.07))
	for b in range(0, 5):
		var age := lb - b
		if age < 0.0 or age > 2.5:
			continue
		ci.draw_arc(c, 300.0 + age * 160.0, 0, TAU, 96, Color(CYAN, 0.12 * (1.0 - age / 2.5)), 2.0, true)
	var e := _ease(lt * 60.0 / n_frames)
	var sc := lerpf(1.035, 1.0, _out_back(clampf(lt / 0.5, 0.0, 1.0))) * lerpf(1.0, 1.015, e)
	ci.draw_set_transform(c, lerpf(-0.012, 0.0, e), Vector2.ONE * sc)
	var scr := Rect2(Vector2(-374.4, -172.8), Vector2(748.8, 345.6))   # 1560 x 720 at 0.48
	var body := scr.grow(15.0)
	Gfx.rrect(ci, body, Color(0.07, 0.075, 0.09), 38, Color(0.32, 0.35, 0.42, 0.9), 2.0)
	Gfx.rrect(ci, body.grow(-3.0), Color(0, 0, 0, 0), 35, Color(1, 1, 1, 0.06), 1.0)
	# two keys on the top edge, a camera dot in the left bezel
	ci.draw_rect(Rect2(body.position + Vector2(body.size.x * 0.62, -3.0), Vector2(58, 3.5)), Color(0.24, 0.26, 0.31))
	ci.draw_rect(Rect2(body.position + Vector2(body.size.x * 0.75, -3.0), Vector2(30, 3.5)), Color(0.24, 0.26, 0.31))
	ci.draw_circle(Vector2(body.position.x + 7.5, 0.0), 3.4, Color(0.02, 0.02, 0.03))
	ci.draw_circle(Vector2(body.position.x + 7.5, 0.0), 1.4, Color(0.16, 0.2, 0.3))
	var pts := _rrect_pts(scr, 22.0)
	if _phone_tex != null:
		var uvs := PackedVector2Array()
		for q in pts:
			uvs.append((q - scr.position) / scr.size)
		ci.draw_colored_polygon(pts, Color.WHITE, uvs, _phone_tex)
	else:
		ci.draw_colored_polygon(pts, Color(0.02, 0.03, 0.05))
	# a soft glass sheen across the top corner
	ci.draw_colored_polygon(PackedVector2Array([scr.position + Vector2(scr.size.x * 0.55, 0), scr.position + Vector2(scr.size.x * 0.75, 0),
		scr.position + Vector2(scr.size.x * 0.42, scr.size.y), scr.position + Vector2(scr.size.x * 0.22, scr.size.y)]), Color(1, 1, 1, 0.025))
	ci.draw_set_transform(Vector2.ZERO)


# ------------------------------------------------------------------ END CARD

func _s_endcard() -> void:
	cam_mode = "none"
	game.hud.visible = false
	for l in cin._world.find_children("*", "Label3D", true, false):
		l.visible = false


func _f_endcard() -> void:
	var k: int = _cin_idx["harbour"]
	cin.seek(cin._starts[k] + 2.0 + lt * 0.45)


# ------------------------------------------------------------------ post effects

func _update_fx() -> void:
	var p := {"zoom": 1.0, "pan": Vector2.ZERO, "smear": 0.0, "chroma": 0.0, "desat": 0.0, "tint": 0.0, "scan": 0.0,
		"flash": 0.0, "fade": 0.0, "vignette": 0.28, "grain": 0.022, "blur": 0.0, "dim": 0.0, "red": 0.0,
		"expo": 1.0, "lift": 0.0}
	var fr := lt * 60.0
	var left := n_frames - fr
	var inn: String = sh.get("in", "cut")
	var act: String = sh["act"]
	if act == "story":
		p["vignette"] = 0.0
		p["grain"] = 0.0
	match inn:
		"fade":
			p["fade"] = clampf(1.0 - lt / 1.0, 0.0, 1.0)
		"flash":
			p["flash"] = 0.85 * exp(-fr / 7.0)
			p["zoom"] = 1.0 + 0.06 * exp(-fr / 6.0)
		"punch":
			p["zoom"] = 1.0 + 0.07 * exp(-fr / 5.0)
			p["chroma"] = 1.2 * exp(-fr / 5.0)
		"whip":
			if fr < 8.0:
				var k := 1.0 - fr / 8.0
				p["smear"] = k * k
				p["pan"] = Vector2(-_whip_dir * 0.08 * k * k, 0)
	# the next shot whips in: smear out of this one
	if shot_i + 1 < Sheet.SHOTS.size() and String(Sheet.SHOTS[shot_i + 1].get("in", "cut")) == "whip" and left < 8.0:
		var k := 1.0 - left / 8.0
		p["smear"] = maxf(p["smear"], k * k)
		p["pan"] = Vector2(_whip_dir * 0.08 * k * k, 0)
	if left < 1.0 and inn == "whip":
		_whip_dir = -_whip_dir
	if S.has("zoom"):
		p["zoom"] *= float(S["zoom"])
	# top-down / map shots: open the exposure, lift the shadows (a blue toe keeps the night)
	match act:
		"tablet_top":
			p["expo"] = 1.45
			p["lift"] = 0.11
			p["vignette"] = 0.18
		"short_clock":
			p["expo"] = 1.35
			p["lift"] = 0.06
		"rewind":
			p["expo"] = 1.3
			p["lift"] = 0.05
		"tw_pup", "tw_move", "tw_bonus":
			p["expo"] = 1.3
			p["lift"] = 0.07
		"tw_power":
			p["expo"] = 1.2
			p["lift"] = 0.05
		"phone":
			p["vignette"] = 0.2
			p["grain"] = 0.012
	match act:
		"rewind":
			var k := clampf(lt / 0.25, 0.0, 1.0)
			p["desat"] = 0.55 * k
			p["tint"] = 0.5 * k
			p["scan"] = 0.9 * k
			p["chroma"] = 1.2 + 0.6 * sin(lt * 23.0)
			p["flash"] = 0.6 * exp(-fr / 6.0)
			p["vignette"] = 0.55
		"wheel_win":
			if fr < 14.0:
				p["tint"] = 0.45 * (1.0 - fr / 14.0)
				p["flash_col"] = CYAN
		"title":
			if lb > 7.4:
				var k := (lb - 7.4) / 0.6
				p["scan"] = k
				p["chroma"] = 3.0 * k
				p["fade"] = k * k * 0.9
		"short_clock":
			p["red"] = 0.18 * clampf(lt / 1.0, 0.0, 1.0)
		"grab":
			if lb >= 2.0:
				var u := (lb - 2.0) * 60.0 / 112.5 * 2.0
				p["red"] = 0.35 * (0.5 + 0.5 * cos(u * PI * 2.0)) * exp(-(lb - 2.0) * 0.4)
				p["flash"] = maxf(p["flash"], 0.55 * exp(-(lb - 2.0) * Sheet.BEAT_F / 5.0))
				p["flash_col"] = Color(1.0, 0.35, 0.3)
				p["zoom"] *= 1.0 + 0.05 * exp(-(lb - 2.0) * Sheet.BEAT_F / 6.0)
		"police":
			p["red"] = 0.12 * (0.5 + 0.5 * cos(lb * PI))
		"cuffed":
			if lb >= 0.5:
				p["flash"] = maxf(p["flash"], 0.45 * exp(-(lb - 0.5) * Sheet.BEAT_F / 6.0))
				p["flash_col"] = Color(1.0, 0.3, 0.28)
				p["red"] = 0.12
		"escaped":
			p["flash_col"] = Color(0.85, 1.0, 0.9)
		"endcard":
			p["dim"] = 0.5
			p["blur"] = 2.2
			p["vignette"] = 0.6
			p["grain"] = 0.0
			var tail := (Sheet.END_BEAT - int(sh["b"])) - lb
			p["fade"] = maxf(p["fade"], clampf(1.0 - tail / 2.0, 0.0, 1.0))
	ui.modulate.a = 1.0 - p["fade"] if act == "endcard" else 1.0
	if inn == "flash" and act in ["wheel_win"]:
		p["flash_col"] = CYAN
	for k in p:
		if k == "flash_col":
			continue
		fx_mat.set_shader_parameter(k, p[k])
	fx_mat.set_shader_parameter("flash_col", p.get("flash_col", Color(1, 1, 1)))
	fx_mat.set_shader_parameter("ctime", frame / 60.0)


# ------------------------------------------------------------------ type and overlays

func _draw_under() -> void:
	if sh.is_empty():
		return
	ci = ui_under
	var act: String = sh["act"]
	if act == "title":
		_draw_title()
	elif act == "phone":
		_draw_phone()


func _draw_ui() -> void:
	if sh.is_empty():
		return
	ci = ui
	if sh["act"] == "endcard":
		_draw_end()
	for c in sh.get("caps", []):
		var a: float = c[0]
		var n: float = c[1]
		if lb >= a and lb < a + n:
			_draw_cap(String(c[2]), String(c[3]), lb - a, a + n - lb)


func _bs(b: float) -> float:
	return b * 60.0 / Sheet.BPM


func _out_back(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)


func _w(f: Font, s: String, size: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Draws "plain *accent* plain" word by word; returns the width.
func _words(f: Font, s: String, pos: Vector2, size: int, age: float, per_word: float, col: Color, acc: Color,
		alpha: float, outline := 0) -> float:
	var x := pos.x
	var space := _w(f, " ", size)
	var i := 0
	for raw in s.split(" "):
		var w: String = raw
		var is_acc := w.begins_with("*") or w.ends_with("*")
		w = w.replace("*", "")
		var wa := age - i * per_word
		if wa > 0.0:
			var k := clampf(wa / 0.16, 0.0, 1.0)
			var sc := lerpf(1.32, 1.0, _out_back(k))
			var ww := _w(f, w, size)
			var c: Color = acc if is_acc else col
			var al := alpha * clampf(wa / 0.07, 0.0, 1.0)
			ci.draw_set_transform(Vector2(x + ww * 0.5, pos.y - size * 0.32 + (1.0 - k) * 8.0), 0.0, Vector2.ONE * sc)
			var o := Vector2(-ww * 0.5, size * 0.32)
			if outline > 0:
				ci.draw_string_outline(f, o + Vector2(0, 3), w, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0, 0, 0, 0.45 * al))
			ci.draw_string(f, o, w, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(c, al))
			ci.draw_set_transform(Vector2.ZERO)
		x += _w(f, w, size) + space
		i += 1
	return x - pos.x - space


func _draw_cap(text: String, style: String, age_b: float, left_b: float) -> void:
	var age := _bs(age_b)
	var left := _bs(left_b)
	var out := clampf(left / 0.18, 0.0, 1.0)
	match style:
		"kinetic", "kinetic_hi", "kinetic_mid":
			var lines := text.split("|")
			var size := 50
			var lh := 54.0
			var x := 70.0
			var y0 := UH - 74.0 - (lines.size() - 1) * lh
			if style == "kinetic_hi":
				y0 = 150.0          # (over a result card: up under the HUD's top bar)
			elif style == "kinetic_mid":
				y0 = UH * 0.5 + 10.0 - (lines.size() - 1) * lh * 0.5     # (left of a centred card)
			# soft scrim for legibility
			var sw := 0.0
			for ln in lines:
				sw = maxf(sw, _w(_f_display, ln.replace("*", ""), size))
			_scrim(Rect2(0, y0 - 80, sw + 220, lines.size() * lh + 120), 0.5 * out)
			var bar_h := clampf(age / 0.18, 0.0, 1.0) * (lines.size() * lh - 6)
			ci.draw_rect(Rect2(x - 22, y0 - 40, 5, bar_h), Color(AMBER, out))
			var n_before := 0
			for i in lines.size():
				var ln: String = lines[i]
				_words(_f_display, ln, Vector2(x + (1.0 - out) * -30.0, y0 + i * lh), size, age - n_before * 0.09, 0.09,
					Color(0.97, 0.97, 0.98), AMBER, out, 10)
				n_before += ln.split(" ").size()
		"big":
			var lines := text.split("|")
			var sizes := [44, 86, 44]
			var y := UH * 0.5 - 70.0
			_scrim_c(Rect2(UW * 0.5 - 460, y - 90, 920, 300), 0.5 * out)
			for i in lines.size():
				var ln: String = lines[i]
				var at: float = [0.0, 1.6, 3.2][mini(i, 2)]
				var size: int = sizes[mini(i, 2)]
				var la: float = age_b - at
				if la < 0.0:
					break
				var f: Font = _f_display
				var w := _w(f, ln.replace("*", ""), size)
				_words(f, ln, Vector2(UW * 0.5 - w * 0.5, y), size, _bs(la), 0.08, Color(0.97, 0.97, 0.98), AMBER, out, 12)
				y += size * 0.5 + 52.0 if i == 0 else size * 0.5 + 40.0
		"echo":
			var size := 40
			var f: Font = _f_display
			var n := int(age * 30.0)
			var s := text.left(n)
			var w := _w(f, text, size)
			var p := Vector2(UW * 0.5 - w * 0.5, UH - 92.0)
			for k in range(4, 0, -1):
				var off := float(k) * 12.0 * (0.35 + 0.65 * exp(-age * 1.6))
				ci.draw_string(f, p - Vector2(off, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(CYAN, out * 0.2 / k))
			ci.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 10, Color(0, 0.05, 0.1, 0.55 * out))
			ci.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(CYAN.lerp(Color.WHITE, 0.45), out))
		"tag":
			var f: Font = _f_ui_bold
			var size := 13
			var w := _w(f, text, size)
			var a := clampf(age / 0.2, 0.0, 1.0) * out
			# (under the HUD's job name when the HUD is up)
			var r := Rect2(12, 50, w + 46, 30) if sh.get("hud", "none") == "all" else Rect2(48, 40, w + 46, 30)
			Gfx.rrect(ci, r, Color(0.02, 0.03, 0.05, 0.72 * a), 15, Color(CYAN, 0.35 * a), 1.0)
			ci.draw_circle(r.position + Vector2(17, 15), 4.5, Color(CYAN, a))
			ci.draw_arc(r.position + Vector2(17, 15), 8.0 + 3.0 * sin(age * 6.0), 0, TAU, 24, Color(CYAN, 0.35 * a), 1.5, true)
			ci.draw_string(f, r.position + Vector2(32, 20), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.92, 0.97, 1.0, a))
		"stamp", "stamp_red", "stamp_good":
			var col := Color(0.98, 0.98, 1.0)
			var edge := AMBER
			if style == "stamp_red":
				col = Color(1.0, 0.93, 0.9)
				edge = RED
			elif style == "stamp_good":
				edge = GREEN
			var size := 150 if text.length() < 6 else 118
			var f: Font = _f_display
			var k := clampf(age / 0.14, 0.0, 1.0)
			var sc := lerpf(1.9, 1.0, _out_back(k))
			var w := _w(f, text, size)
			var a := clampf(age / 0.05, 0.0, 1.0) * out
			var cpos := Vector2(UW * 0.5, UH * 0.5 + 8.0)
			ci.draw_set_transform(cpos, -0.05, Vector2.ONE * sc * (1.0 + 0.03 * age))
			ci.draw_string_outline(f, Vector2(-w * 0.5 + 7, size * 0.34 + 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4,
				Color(0, 0, 0, 0.55 * a))
			ci.draw_string(f, Vector2(-w * 0.5 + 7, size * 0.34 + 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.55 * a))
			ci.draw_string_outline(f, Vector2(-w * 0.5, size * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 14, Color(edge, a))
			ci.draw_string(f, Vector2(-w * 0.5, size * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, a))
			ci.draw_set_transform(Vector2.ZERO)
		"subtitle":
			var a := clampf(age / 0.4, 0.0, 1.0) * out
			var s := " ".join(text.to_upper().split(""))
			var f: Font = _f_ui_bold
			var w := _w(f, s, 15)
			ci.draw_string(f, Vector2(UW * 0.5 - w * 0.5, UH * 0.5 + 96.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.75, 0.8, 0.86, a))


func _scrim(r: Rect2, a: float) -> void:
	if a <= 0.0:
		return
	var n := 14
	for i in n:
		var k := float(i) / n
		var rr := Rect2(r.position + Vector2(0, r.size.y * k), Vector2(r.size.x * (1.0 - 0.35 * k), r.size.y / n + 1))
		var aa := a * 0.55 * sin(k * PI)
		var steps := 8
		for j in steps:
			var kx := float(j) / steps
			ci.draw_rect(Rect2(rr.position + Vector2(rr.size.x * kx, 0), Vector2(rr.size.x / steps + 1, rr.size.y)),
				Color(0, 0, 0, aa * (1.0 - kx)))


func _scrim_c(r: Rect2, a: float) -> void:
	if a <= 0.0:
		return
	var c := r.get_center()
	for i in 12:
		var k := float(i) / 12.0
		var s := r.size * (1.0 - k * 0.75)
		ci.draw_rect(Rect2(c - s * 0.5, s), Color(0, 0, 0, a * 0.09))


func _logo(c: Vector2, size: int, age: float, alpha: float) -> void:
	var f: Font = _f_display
	var text := "ECHO LOOP"
	var w := _w(f, text, size)
	var settle := 1.0 - exp(-age * 3.2)
	for k in range(5, 0, -1):
		var off := Vector2(-k * 34.0 * (1.0 - settle) - k * 5.0, 0)
		ci.draw_string(f, c + off + Vector2(-w * 0.5, size * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(CYAN, alpha * 0.17 / k))
	var punch := 1.0 + 0.12 * exp(-age * 9.0)
	ci.draw_set_transform(c, 0.0, Vector2.ONE * punch)
	ci.draw_string(f, Vector2(-w * 0.5, size * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.96, 0.97, 0.98, alpha))
	ci.draw_set_transform(Vector2.ZERO)


func _draw_title() -> void:
	# deep night backdrop with echo rings pulsing out on every beat
	ci.draw_rect(Rect2(0, 0, UW, UH), Color(0.012, 0.016, 0.028))
	var c := Vector2(UW * 0.5, UH * 0.5 - 16.0)
	for i in 10:
		var k := float(i) / 10.0
		ci.draw_circle(c, 520.0 * (1.0 - k), Color(0.04, 0.07, 0.12, 0.07))
	for b in range(0, 8):
		var age := lb - b
		if age < 0.0 or age > 2.5:
			continue
		var r := 120.0 + age * 190.0
		ci.draw_arc(c, r, 0, TAU, 96, Color(CYAN, 0.16 * (1.0 - age / 2.5)), 2.0, true)
	var age_s := _bs(lb)
	_logo(c, 118, age_s, clampf(age_s / 0.08, 0.0, 1.0))
	var lw := 330.0 * _ease(clampf((lb - 0.8) / 1.2, 0.0, 1.0))
	ci.draw_rect(Rect2(c.x - lw * 0.5, c.y + 58, lw, 3), AMBER)
	# the crew's four shapes, one per beat
	var cols := [Gfx.PLAYER["A"], Gfx.PLAYER["B"], Gfx.PLAYER["C"], Gfx.PLAYER["D"]]
	for i in 4:
		var at := 3.0 + i * 0.5
		if lb < at:
			continue
		var k := clampf((lb - at) / 0.3, 0.0, 1.0)
		var p := Vector2(c.x - 54 + i * 36, c.y + 140)
		Gfx.player_shape(ci, Gfx.SEATS[i], p, 8.0 * _out_back(k), cols[i])
		Gfx.player_shape(ci, Gfx.SEATS[i], p + Vector2(-7, 0), 8.0 * _out_back(k), Color(CYAN, 0.25), 1.5)


func _draw_end() -> void:
	var c := Vector2(UW * 0.5, UH * 0.5 - 70.0)
	var a0 := clampf(_bs(lb) / 0.12, 0.0, 1.0)
	_logo(c, 112, _bs(lb), a0)
	var lw := 300.0 * _ease(clampf((lb - 0.5) / 1.0, 0.0, 1.0))
	ci.draw_rect(Rect2(c.x - lw * 0.5, c.y + 54, lw, 3), AMBER)
	var lines := [
		[1.5, "Your past runs are the crew.", _f_display_light, 26, Color(0.85, 0.9, 0.95)],
		[3.0, "Play free in your browser", _f_display, 34, Color(0.98, 0.98, 1.0)],
		[4.0, "yhang777.github.io/TakeItBack", _f_ui_bold, 18, AMBER],
		[5.0, "1–4 players  ·  online or solo  ·  browser and Windows", _f_ui, 13, Color(0.7, 0.75, 0.82)],
	]
	var y := c.y + 110.0
	for ln in lines:
		var at: float = ln[0]
		var k := clampf((lb - at) / 0.5, 0.0, 1.0)
		if k > 0.0:
			var f: Font = ln[2]
			var size: int = ln[3]
			var w := _w(f, ln[1], size)
			ci.draw_string(f, Vector2(c.x - w * 0.5, y + (1.0 - _ease(k)) * 10.0), ln[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size,
				Color(ln[4], k))
		y += float(ln[3]) + 26.0
