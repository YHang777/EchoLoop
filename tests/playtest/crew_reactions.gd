extends SceneTree
## Character reaction review (docs/ART_BIBLE.md "Crew" / "Guards"): every reaction side by
## side, frozen at five moments after it starts, stacked into one contact sheet per row.
##   crew: spotted, loot grab, jump (anticipation), landing, shove, toss, echo pop-in, cuffed
##   more: an idle fidget (after 3 s still), walk start / stop, guards' "huh?" and startle
## Run:  godot --path . --script res://tests/playtest/crew_reactions.gd -- --no-save [tag=r1]
##   emotes: wave, thumbs-up, "shh", victory hop, the held "busted" slump; the loot twinkle and
##   the echo's floor ring
## Run:  ... -- --no-save [tag=r1] [only=<row prefix>]
## Writes shots/art_rx_<tag>_<crew1|crew2|crew3|guards|emotes1|emotes2>.png (gitignored).

const MOMENTS := [0.05, 0.14, 0.28, 0.5, 0.95]
const H := 560
const COLS := [Color(0.36, 0.64, 0.95), Color(0.95, 0.6, 0.3), Color(0.35, 0.85, 0.55), Color(0.92, 0.42, 0.75)]


func _initialize() -> void:
	_run.call_deferred()


func _world(vp: SubViewport) -> Node3D:
	var w := Node3D.new()
	vp.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.06, 0.08)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.52, 0.66)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.environment.glow_enabled = true
	env.environment.glow_hdr_threshold = 1.35
	w.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.7, 0.45, 0)
	key.light_color = Color(1.0, 0.8, 0.6)
	key.light_energy = 1.1
	key.shadow_enabled = true
	w.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.35, 2.7, 0)
	rim.light_color = Color(0.55, 0.7, 1.0)
	rim.light_energy = 0.8
	w.add_child(rim)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 12)
	floor.mesh = pm
	floor.material_override = Cute.pbr(Color(0.2, 0.2, 0.23), 0.8)
	w.add_child(floor)
	var cam := Camera3D.new()
	cam.fov = 24
	w.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.3, 7.2), Vector3(0, 0.8, 0))
	return w


## One row: `specs` = [[kind, label], ...]; returns a contact sheet of MOMENTS.
func _row(specs: Array, moments: Array = MOMENTS, yaw := PI + 0.3) -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(1920, H)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w := _world(vp)
	var figs: Array = []
	var n := specs.size()
	for i in n:
		var kind: String = specs[i]
		var c: Dictionary
		if kind in GUARD_KINDS:
			var gk: String = {"startle": "guard", "huh": "hound", "scratch": "chief", "yawn": "sleepy",
				"scratch_w": "guard", "yawn_w": "guard", "gotcha": "guard", "gotcha_c": "chief",
				"watch_w": "guard", "stretch_w": "guard", "watch_c": "chief"}[kind]
			c = Cute.watchman() if gk == "guard" else GuardModels.make(gk)
			c["kind"] = gk
			if not old:
				Cute.guard_rim(c["root"])
		elif kind.begins_with("echo"):
			# the echo tint ladder (heist3d _make_character): one player's echoes from loops 1..4
			c = Cute.thief(COLS[0], true, {})
			for m: MeshInstance3D in c["root"].find_children("*", "MeshInstance3D", true, false):
				if m.material_override is ShaderMaterial and (m.material_override as ShaderMaterial).shader == Cute._holo_shader:
					m.set_instance_shader_parameter("echo_k", float(kind.substr(4)))
		else:
			c = Cute.thief(COLS[i % 4], kind == "pop", {})
		c["seed"] = 0.0
		c["rx"] = kind
		w.add_child(c["root"])
		(c["root"] as Node3D).position = Vector3((i - (n - 1) * 0.5) * 1.6, 0, 0)
		(c["root"] as Node3D).rotation.y = yaw
		figs.append(c)
	# settle half a second, then start every reaction at once
	var dt := 1.0 / 60.0
	var tt := 0.0
	for f in 30:
		tt += dt
		_step(figs, dt, tt, -1.0)
		await process_frame
	for c: Dictionary in figs:
		match String(c["rx"]):
			"fidget":
				c["still"] = 3.0
			"start", "stop", "startle", "huh", "scratch", "scratch_w":
				pass
			"gotcha_c":
				Cute.trigger(c, "gotcha")
			"yawn", "yawn_w":
				Cute.trigger(c, "yawn")
			"watch_w", "watch_c":
				Cute.trigger(c, "watch")
			"stretch_w":
				Cute.trigger(c, "stretch")
			"high5":
				c["h5_side"] = 1.0 if figs.find(c) % 2 == 0 else -1.0
				Cute.emote(c, "party")
				Cute.trigger(c, "high5")
			"cuffed", "echo0", "echo1", "echo2", "echo3":
				pass
			"wave", "thumbs", "shh", "victory", "faint", "twirl", "bonk", "sideeye", "roll", "slide", "party", "flex":
				Cute.emote(c, String(c["rx"]))
			"busted":
				Cute.set_slump(c, true)
			_:
				Cute.trigger(c, String(c["rx"]))
				if c["rx"] == "pop":
					(c["model"] as Node3D).scale = Vector3.ONE * 0.01
	var sheet := Image.create(1920, H * moments.size(), false, Image.FORMAT_RGBA8)
	var since := 0.0
	for mi in moments.size():
		while since < float(moments[mi]):
			since += dt
			tt += dt
			_step(figs, dt, tt, since)
			await process_frame
		await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(im, Rect2i(0, 0, 1920, H), Vector2i(0, H * mi))
	vp.queue_free()
	return sheet


func _step(figs: Array, dt: float, tt: float, since: float) -> void:
	for c: Dictionary in figs:
		var kind: String = c["rx"]
		match kind:
			"startle", "huh", "scratch", "yawn", "scratch_w", "yawn_w", "gotcha", "gotcha_c", "watch_w", "stretch_w", "watch_c":
				var on := since >= 0.0
				var sus := (1.0 if kind == "startle" else 0.6) if on else 0.0
				if kind.begins_with("scratch"):
					sus = 0.0 if on else 0.6
				elif kind.begins_with("yawn") or kind.begins_with("gotcha") or kind.begins_with("watch") or kind.begins_with("stretch"):
					sus = 0.0
				if c.has("kind") and GuardModels.has_model(String(c["kind"])):
					GuardModels.animate(c, {}, dt, tt, sus, false, false)
				else:
					Cute.animate_guard(c, dt, tt, kind == "startle" and on, sus)
				Cute.guard_react(c, dt, sus, kind == "startle" and on, false)
			_:
				var walking := (kind == "start" and since >= 0.0) or (kind == "stop" and since < 0.0) or kind in ["walk", "turn", "carry"]
				var alert := kind == "spot" and since >= 0.0
				var loot := (kind == "loot" and since >= 0.0) or kind == "carry"
				if kind in ["turn", "carry"]:     # a quick zig-zag: the soft bits lag and swing out
					(c["root"] as Node3D).rotation.y = PI + 0.3 + sin(maxf(since, 0.0) * 7.0) * 0.9
				var cuffed := kind == "cuffed" or (kind == "caught" and since >= 0.0)
				Cute.animate_thief(c, dt, tt, walking, alert or cuffed, loot, false, cuffed)


const GUARD_KINDS := ["startle", "huh", "scratch", "yawn", "scratch_w", "yawn_w", "gotcha", "gotcha_c", "watch_w",
	"stretch_w", "watch_c"]
var old := false    # old: the "before" (no secondary motion, no guard rim)


func _run() -> void:
	var tag := "r1"
	old = "old" in OS.get_cmdline_user_args()
	Cute.secondary = not old
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
	var rows := {"crew1": ["spot", "loot", "jump", "land"], "crew2": ["shove", "toss", "pop", "cuffed"],
		"crew3": ["fidget", "start", "stop", "bump"], "guards": ["startle", "huh"],
		"emotes1": ["wave", "thumbs", "shh", "victory"], "emotes2": ["busted", "loot", "pop"],
		"gemotes1": ["startle", "scratch_w", "yawn_w"], "gemotes2": ["scratch", "yawn", "huh"],
		"echoes": ["echo0", "echo1", "echo2", "echo3"], "overlap": ["turn", "carry", "turn", "carry"],
		"gsil": ["startle", "scratch", "yawn", "huh"], "caught": ["caught", "gotcha", "caught", "gotcha_c"],
		"wheel1": ["party", "twirl", "flex", "slide"], "wheel2": ["faint", "roll", "sideeye", "bonk", "bonked"],
		"social": ["high5", "high5", "meet", "dizzy", "loot"], "gfid": ["watch_w", "stretch_w", "gotcha", "watch_c"]}
	const WHEEL_AT := [0.15, 0.35, 0.6, 0.9, 1.3, 1.9]
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
	for k: String in rows:
		if only != "" and not k.begins_with(only):
			continue
		var im: Image
		if k == "wheel2":
			im = await _row(rows[k], WHEEL_AT, PI + 1.1)     # side on: the faint and the roll read in profile
		elif k.begins_with("wheel") or k == "social" or k == "gfid":
			im = await _row(rows[k], WHEEL_AT)
		else:
			im = await _row(rows[k])
		im.save_png("res://shots/art_rx_%s_%s.png" % [tag, k])
	quit()
