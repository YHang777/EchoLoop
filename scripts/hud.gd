class_name Hud
extends Control
## All screen-space UI, drawn in code, in three canvas layers so that only what
## changes gets re-recorded:
##   this node  - the players' 3D views (static draw commands; the textures update by themselves)
##   _slow      - bars, timeline, minimap frame, prompts, cards: redrawn at SLOW_HZ
##   _fast      - things that move with the camera or animate every frame: objective
##                marker, watch meter, banners, lock-picking, flashes

# the UI canvas: 1152 x 648 at 16:9, wider on ultrawide, taller on 16:10 / 4:3 (aspect
# "expand"); set by the game each frame (Gfx.ui_size). Lay out from the edges / centre.
static var W := 1152.0
static var H := 648.0
const LEVEL_RECT := Rect2(0, 56, 1152, 544)
const SLOW_HZ := 20.0
## The browser: the slow layers at 12 Hz (recording them was ~3 ms a frame on a mid-range
## phone: at 20 fps the 20 Hz layer was re-recorded every frame).
const SLOW_HZ_WEB := 12.0

var game  # game.gd
var title_sel := 0
var confetti: Array = []
var ci: CanvasItem = self    # the layer currently being drawn
var _slow: Control
var _fast: Control
var _slow_t := 0.0
var _slow2: Control           # the second half of the slow layer (timeline, feed, cards), recorded a frame later
var _slow2_due := false
var _view_sig := ""
var _title_since := -1.0
var _last_title_draw := -10.0
var _last_title_frame := -10      # (a slow PC's long frame is not "the title was away")
var _modal_at := {}            # modal name -> when it opened (pause, confirm: their entrance motion)
var _blur: ColorRect           # the blurred backdrop behind modals (render only)
var _compass := {}             # PlayerView -> {yaw, pos, at}: the compass shows while you move
const TITLE_ITEMS := [["Loop heists", "The first game: your past runs help you"], ["Jobs & hideout", "Daily job, weekly heist, crime spree"],
	["Play online", "Online co-op (room codes, LAN)"], ["Direct IP", "Online co-op by IP address, or on one network (LAN)"],
	["Settings", "Graphics, audio, controls and accessibility"], ["Story", "Replay the intro: how the crew began"],
	["Guide", "A short practice heist that teaches the basics"], ["Quit", "Close the game"],
	["The Rush", "Rob a place, alone or with friends"]]      # (drawn first: DemoMode.TITLE_ORDER)
## A title row's subtitle: the demo's Jobs & hideout row names nothing that's full-game only.
static func title_sub(i: int) -> String:
	return "Your hideout, Casing jobs and the trophy shelf" if i == 1 and DemoMode.active() else String(TITLE_ITEMS[i][1])
const EDGE := 20.0             # the HUD's right / left inset: top-bar plates and the briefing panels
var _title_msg := ""
var _title_msg_at := -10.0
var fx := HudFx.new()          # game feel: sparkles, pops, pulses (scripts/hud_fx.gd; render only)
var _press_at := -10.0         # Enter / A on a menu row: its press squish


const BLUR_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 6.0 * amount;
	float lod = 2.5 * amount;
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb * 0.25;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, px.y), lod).rgb * 0.1875;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, px.y), lod).rgb * 0.1875;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, -px.y), lod).rgb * 0.1875;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, -px.y), lod).rgb * 0.1875;
	COLOR = vec4(c * (1.0 - 0.3 * amount), amount);
}
"""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.hud = self
	# modals (pause, confirm, settings / receipt over a heist) blur the scene behind them;
	# hidden (zero cost) the rest of the time
	_blur = ColorRect.new()
	_blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = BLUR_SHADER
	_blur.material = sm
	_blur.visible = false
	add_child(_blur)
	for i in 3:
		var c := Control.new()
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		if i == 0:
			_slow = c
			c.draw.connect(func(): _layer(c, _draw_slow))
		elif i == 1:
			_slow2 = c
			c.draw.connect(func(): _layer(c, _draw_slow2))
		else:
			_fast = c
			c.draw.connect(func(): _layer(c, _draw_fast))
	if OS.has_feature("web") and not Heist3D._web_hidden("hudcache"):
		for c in [_slow, _slow2]:
			_cache_layer(c)


# ---------------------------------------------------------------- browser: cached slow layers
# In the browser every 2D batch costs dozens of WebGL calls (vertex setup through ANGLE), and
# the slow layers (top bars, timeline, feed, the title's menu) are hundreds of batches that
# change only when redrawn (SLOW_HZ, or when the title changes). Each one is drawn into its own
# transparent SubViewport only on the frames it is redrawn, and the HUD draws that texture: one
# quad a frame. The render target's colour comes out premultiplied (2D mix blending into a
# cleared, transparent target), so the quad blends as premultiplied alpha. Render only.

var _caches: Array = []      # {"layer", "vp", "proxy", "mod", "scale"}
var _cache_odd := false


func _cache_layer(c: Control) -> void:
	var at := c.get_index()
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	vp.size_2d_override_stretch = true
	var proxy := Control.new()
	proxy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	proxy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := CanvasItemMaterial.new()
	pm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	proxy.material = pm
	remove_child(c)
	add_child(proxy)
	move_child(proxy, at)
	proxy.add_child(vp)
	vp.add_child(c)
	var e := {"layer": c, "vp": vp, "proxy": proxy, "mod": c.modulate, "scale": c.scale, "pivot": c.pivot_offset}
	_caches.append(e)
	proxy.draw.connect(func(): proxy.draw_texture_rect(vp.get_texture(), Rect2(Vector2.ZERO, proxy.size), false))
	c.draw.connect(func(): vp.render_target_update_mode = SubViewport.UPDATE_ONCE)
	_fit_cache(e)


## The render target is the window's pixel size, its 2D canvas the HUD's (sharp on HiDPI).
func _fit_cache(e: Dictionary) -> void:
	var vp: SubViewport = e["vp"]
	var root := get_tree().root if is_inside_tree() else null
	if root == null:
		return
	var px := Vector2i(root.size)
	var ui := Vector2i(get_viewport_rect().size.round())
	if px.x < 1 or px.y < 1 or ui.x < 1 or ui.y < 1:
		return
	if vp.size != px or vp.size_2d_override != ui:
		vp.size = px
		vp.size_2d_override = ui
		(e["layer"] as Control).queue_redraw()
		(e["proxy"] as Control).queue_redraw()
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Each frame: a cached layer whose look changed without a redraw (fade, HUD size) renders again.
func _update_caches() -> void:
	for e in _caches:
		var c: Control = e["layer"]
		_fit_cache(e)
		if c.modulate != e["mod"] or c.scale != e["scale"] or c.pivot_offset != e["pivot"]:
			e["mod"] = c.modulate
			e["scale"] = c.scale
			e["pivot"] = c.pivot_offset
			(e["vp"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


func _layer(c: CanvasItem, fn: Callable) -> void:
	ci = c
	if game != null and game.level != null:
		var t0 := Time.get_ticks_usec()
		Gfx.font_context(c.get_instance_id())     # (each layer its own shaped-text cache: Gfx.font_context)
		fn.call(Gfx.now())
		Gfx.font_context_end()
		if WebProf.on:
			WebProf.add("hud_draw_" + str(fn.get_method()).trim_prefix("_draw_"), Time.get_ticks_usec() - t0)
	ci = self


## Browser: the title layer is re-recorded only while it changes. Each re-record rebuilt every
## rounded box / polygon's GPU buffer, which through Chrome's Direct3D path held the title at
## ~30 fps on built-in GPUs; between changes the recorded drawing is simply shown again.
var _title_sig := ""
var _title_busy_until := 0.0


## (web snapshot, game.gd) would the title redraw now? Same test, without touching the timers.
func _title_changing_peek() -> bool:
	var now := Gfx.now()
	var sig := "%d|%d|%s|%s|%s" % [game.menu_sel, title_sel, game.title_msg, Vector2(W, H), game.job_choices()]
	return sig != _title_sig or now < _title_busy_until or now - _title_since < 1.6 or (_title_msg != "" and now - _title_msg_at < 9.5) \
		or now - _press_at < 0.3


## The live title is back (web snapshot off): record it again on this frame.
func title_poke() -> void:
	_title_busy_until = maxf(_title_busy_until, Gfx.now() + 0.2)


func _title_changing() -> bool:
	var now := Gfx.now()
	_last_title_draw = now      # still on the title: no entrance replay when it next redraws (_title_t0)
	_last_title_frame = Engine.get_process_frames()
	var sig := "%d|%d|%s|%s|%s" % [game.menu_sel, title_sel, game.title_msg, Vector2(W, H), game.job_choices()]
	if sig != _title_sig:
		_title_sig = sig
		_title_busy_until = now + 0.9      # the selection glides settle in well under a second
	return now < _title_busy_until or now - _title_since < 1.6 or (_title_msg != "" and now - _title_msg_at < 9.5) \
		or now - _press_at < 0.3      # (the press squish on the selected row)


func _process(delta: float) -> void:
	if not WebProf.on:
		_process_body(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_body(delta)
	WebProf.add("hud_proc", Time.get_ticks_usec() - t0)


func _process_body(delta: float) -> void:
	if not _caches.is_empty():
		_update_caches()
	if game == null or game.level == null:
		return
	# views: re-record only when which viewport is shown (or where) changes
	var sig := ""
	for v in game.views:
		if v.active:
			sig += "%d%s" % [v.index, v.rect]
	if sig != _view_sig:
		_view_sig = sig
		queue_redraw()
	var st: String = game.state_name()
	_update_blur(st)
	# the end scenes play like a little cutscene: the heist HUD (top bars, timeline) dims to
	# ~12% and comes back with the card; the win's Haul tally (slow2) stays bright
	var cut := Ui.glide("hud_cut", 1.0 if game.crew_beat_on() else 0.0, 7.0)
	var ma := 1.0 - 0.88 * cut
	if not is_equal_approx(_slow.modulate.a, ma):
		_slow.modulate.a = ma
	fx.observe(game, delta)
	var me0: Actor = game.lives[0] if st == "PLAYING" and not game.lives.is_empty() else null
	var hot: bool = st == "PLAYING" and (fx.slow_hot() or _heart_hot() or (me0 != null and me0.down > Rush.DOWN - 12))      # (flattened: the carried loot's chip goes at once)
	if hot and Ui.lite:      # built-in GPU in the browser: the top bar's pops and heartbeat at 30 Hz, not every frame
		_lite_odd = not _lite_odd
		hot = _lite_odd
	var animating: bool = Gfx.now() - game.fx_card_at < 2.4 or st == "TITLE" or st == "LOBBY" or settings_open() \
		or game.get("pause_open") == true or hot or (game.get("go_count_at") != null and float(game.go_count_at) > Gfx.now() - 0.3)
	if animating and st == "TITLE" and OS.has_feature("web") and not settings_open() and game.get("pause_open") != true:
		animating = _title_changing()
	var skip_slow := false
	if animating and not _caches.is_empty() and (st == "TITLE" or st == "LOBBY"):
		# browser, cached layers: the menu's glides re-record at half the frame rate (every
		# other frame shows the cached picture: one quad instead of hundreds of batches)
		_cache_odd = not _cache_odd
		skip_slow = _cache_odd
	# settings hook: HUD size shrinks the heist overlays towards the centre (menus stay full size)
	var k: float = GameSettings.inst().hud_scale() if st == "PLAYING" and game.get("pause_open") != true else 1.0
	if _slow.scale.x != k or _slow.pivot_offset != Vector2(W, H) / 2.0:
		for c: Control in [_slow, _slow2, _fast]:
			c.pivot_offset = Vector2(W, H) / 2.0
			c.scale = Vector2(k, k)
	# frame pacing: the slow layer is recorded in two halves on different frames, neither on
	# a sim tick's frame (Gfx.busy_frame), so no one frame pays for all of it (1-4 ms)
	_slow_t -= delta
	var calm := not Gfx.busy_frame()
	if skip_slow:
		pass
	elif animating:
		_slow.queue_redraw()
		_slow2.queue_redraw()
		_slow2_due = false
	elif _slow2_due and calm:
		_slow2_due = false
		_slow2.queue_redraw()
	elif _slow_t <= 0.0 and calm:
		_slow_t = 1.0 / (SLOW_HZ_WEB if OS.has_feature("web") else SLOW_HZ)
		_slow.queue_redraw()
		_slow2_due = true

	if _web_half_rate(st):
		pass     # browser: the in-heist overlays at 30 Hz (each redraw rebuilds their GPU buffers)
	elif not Gfx.busy_frame() or _fast_skipped:
		_fast.queue_redraw()
		_fast_skipped = false
	else:
		_fast_skipped = true    # frame pacing: a sim tick's frame (Gfx.busy_frame); never twice in a row


var _fast_skipped := false
var _lite_odd := false
var _web_odd := false


## Browser, plain heist play only: skip every other fast-layer redraw. Interactive overlays
## (lockpick, keypad, tablet, ping wheel, pause, confirm) keep the full rate.
func _web_half_rate(st: String) -> bool:
	if not OS.has_feature("web") or st != "PLAYING":
		return false
	var cf = game.get("confirm")
	if game.lockpick != null or game.get("keypad_open") == true or game.get("tablet_up") == true or game.ping_wheel or game.get("emote_wheel") == true \
			or game.get("pause_open") == true or (cf != null and not cf.is_empty()):
		return false
	_web_odd = not _web_odd
	return _web_odd


## Blur behind modals: glides in / out over ~200 ms, off entirely when no modal is up.
func _update_blur(st: String) -> void:
	var cf = game.get("confirm")
	var pay = game.prog.payout_ui if game.prog != null else null
	var want: bool = st not in ["TITLE", "LOBBY"] and (game.get("pause_open") == true or (cf != null and not cf.is_empty())
		or settings_open() or (pay != null and pay.visible and not game.crew_beat_on()))   # (the end scene plays sharp)
	var k := Ui.glide("hud_blur", 1.0 if want else 0.0, 14.0)
	_blur.visible = k > 0.01
	if _blur.visible:
		(_blur.material as ShaderMaterial).set_shader_parameter("amount", k)


func settings_open() -> bool:
	return game != null and game.get("settings_open") == true


func _draw() -> void:
	if game == null or game.level == null:
		return
	for v in game.views:
		if v.active:
			draw_texture_rect(v.vp.get_texture(), v.rect, false)
	if game.split_active():
		draw_rect(Rect2(W / 2.0 - 1.5, 0, 3, H), Color(0.02, 0.02, 0.04))
	if game.rush_ui != null:
		game.rush_ui.draw_slit(self, W, H)


func _draw_slow(t: float) -> void:
	var st: String = game.state_name()
	if st == "TITLE":
		_draw_title(t)
		return
	if st == "LOBBY":
		_draw_lobby(t)
		return
	_modal_t0("lobby", false)
	if st == "PLAYING":
		for v in game.views:
			if v.active and v.actor:
				_draw_view_overlay_slow(v, t)
	if _result_card_up():
		return      # a result card up: no frozen top bar behind it
	_draw_top_bar(t)
	ModesHud.draw_top(ci, game, t)      # game modes: mode chip, modifiers, speedrun clock
	TwistsHud.draw_top(ci, game, t)     # heist twists: the next twist moment (twists_hud.gd)
	if game.crew_beat_on():
		_draw_timeline(t)               # (on this layer while the end scene dims it)


## The slow layer's second half (drawn over the first): timeline, feed, vote, state cards.
func _draw_slow2(t: float) -> void:
	feed_box = Rect2()
	var st: String = game.state_name()
	if st == "TITLE" or st == "LOBBY":
		return
	var scene: bool = game.crew_beat_on()
	if not scene and not _result_card_up():
		_draw_timeline(t)
	if st != "BRIEFING" and game.get("tablet_up") != true and not scene:
		_draw_feed(t)     # (hidden under the planning tablet)
	if st == "PLAYING" and game.get("tablet_up") != true:
		_draw_vote(t)     # (the tablet covers the play area: no pill poking out from under it)
	var desync_msg: String = game.net.desync_banner() if st == "PLAYING" else ""   # stays up until the loop restarts
	if desync_msg != "":
		_draw_desync(desync_msg)
	match st:
		"BRIEFING":
			if not game.replay_on() and not game.level.rush:     # (the Rush has its own page. Rewind replay plays over the map: loop_choice.gd)
				_draw_briefing(t)
				if (not Ui.compact or brief_tab == 1) and not game.loop_choice_up():     # (the choice panel sits there)
					ModesHud.draw_briefing(ci, game, t)
			_draw_go_count()
		"FAILED":
			_draw_failed(t)
		"WON":
			_draw_won(t)
			ModesHud.draw_won(ci, game, t, Results.card_rect(self, t))
		"OUT_OF_TURNS" when game.level != null and game.level.rush:
			pass      # (its own result page: rush_ui.gd)
		"OUT_OF_TURNS":
			_draw_card(t, "OUT OF LOOPS", Gfx.DANGER, "The heist took too many loops.\nUndo a loop and try a tighter plan.",
				[["BACKSPACE", "Undo last loop"], ["R", "Restart heist"], ["ESC", "Menu"]])


## Sound captions (Settings > Comfort > Sound captions): the sounds that carry meaning in a
## heist, as short pills over the hint bar, with an arrow to where each came from. Display only.
const SOUND_CAPS := {"door": "Door", "unlock": "Lock clicks", "clunk": "Heavy clunk", "creak": "Creak",
	"code_ok": "Keypad chime", "code_bad": "Keypad buzz", "power_off": "Power cut", "power_on": "Power back on",
	"radio_on": "Radio call", "radio_off": "Radio goes quiet", "alarm": "Alarm!", "siren": "Police sirens",
	"cuffs": "Cuffs snap", "paradox": "An echo got cuffed", "tape_end": "Tape loop ends", "relay_fail": "Relay fails",
	"scale_tip": "Floor scale tips", "fall": "Something falls", "chute": "Mail chute", "spotted": "Spotted!",
	"huh": "Guard: \"Huh?\"", "guard_alert": "Guard: \"!\"", "steps": "Footsteps nearby", "laser": "Laser tripped!",
	"rewind": "Time rewinds", "grab": "Picked something up", "coin": "Coin pocketed", "keyturn": "Key turns",
	"ping_here": "Ping: Here", "ping_guard": "Ping: Guard!", "ping_loot": "Ping: Loot", "ping_door": "Ping: Door",
	# the Night Cat (guards/guard_types.gd): it spots a laser dot, sniffs a still body, purrs after a chase
	"meow": "Cat: \"Meow!\" (it saw the dot)", "sniff": "Cat: \"Sniff sniff?\"", "purr": "Cat purrs", "pointer": "Laser pointer clicks",
	# the guards' barks (GuardVoice.CAP_KEY; each voice set gives its own words, GuardVoice.WORDS)
	"g_hey": "Guard: \"Hey!\"", "g_search": "Guard mutters", "g_giveup": "Guard sighs", "g_gotcha": "Guard: \"Ha-ha!\"",
	"g_talk": "Guards chatter", "g_idle": "Guard whistles", "g_sleep": "Guard snores"}
## Captions that mean trouble: drawn with the danger edge (their words say it too: not colour alone).
const CAP_BAD := ["alarm", "siren", "spotted", "guard_alert", "laser", "cuffs", "paradox", "ping_guard", "g_hey", "g_gotcha"]
const CAP_S := 2.4
const STEPS_R := 6.0 * 32.0        # px (Level.TILE): a guard walking this close is "nearby"
var _caps: Array = []      # [text, world px or null, when, name]
var _steps_at := -10.0
var _guard_last := {}      # guard index -> last seen position (the footsteps watcher)


## Shows a caption for sound `name` (a SOUND_CAPS key) heard at sim position `pos` (or
## null: no direction). `text` replaces the usual words. The same sound again refreshes
## its pill instead of stacking a second one.
## Danger barks (a guard's "Hm?" / "Hey!"): two guards saying it get a caption each.
const PER_SOURCE_CAPS := ["huh", "g_hey"]


func sound_caption(name: String, pos = null, text := "") -> void:
	if not SOUND_CAPS.has(name) or not GameSettings.inst().get_b("sound_captions"):
		return
	var now := Gfx.now()
	var txt: String = text if text != "" else String(SOUND_CAPS[name])
	for c in _caps:
		if c[3] == name and not (name in PER_SOURCE_CAPS and pos != null and c[1] != null
				and (c[1] as Vector2).distance_to(pos) > 48.0):
			if pos != null:
				c[1] = pos
			if text != "":
				c[0] = text
			c[2] = now - minf(0.12, now - float(c[2]))     # (already faded in: stays solid)
			return
	_caps.append([txt, pos, now, name])
	if _caps.size() > 3:
		_caps.pop_front()


## Captions read off the simulation's event lines (display only): a laser catching someone,
## a guard's "!" (nearly spotted), picking something up.
func caption_event(e: String) -> void:
	if " by a laser" in e:
		sound_caption("laser")
	elif " was nearly spotted by " in e:
		sound_caption("guard_alert")
	elif " grabbed the " in e:
		sound_caption("grab", null, "Picked up the " + e.get_slice(" grabbed the ", 1).trim_suffix("!"))
	elif " caught the " in e:
		sound_caption("grab", null, "Caught the " + e.get_slice(" caught the ", 1).trim_suffix("!"))


## Footsteps nearby: a guard walking within STEPS_R of you, out of sight (behind you or off
## to the side), gets a caption with its direction. Display only, a few times a second.
func _watch_steps() -> void:
	var now := Gfx.now()
	if now - _steps_at < 0.3 or not GameSettings.inst().get_b("sound_captions"):
		return
	_steps_at = now
	var v = game.local_view()
	var me = v.actor if v != null else null
	if me == null or game.level == null:
		return
	var best = null
	var best_d := STEPS_R
	var gs: Array = game.level.guards
	for i in gs.size():
		var p: Vector2 = gs[i]["pos"]
		var last: Vector2 = _guard_last.get(i, p)
		_guard_last[i] = p
		if p.distance_to(last) < 2.0:
			continue              # standing (or asleep): no steps
		var d: float = p.distance_to(me.position)
		if d >= best_d:
			continue
		if v.get("cam") != null:
			var s: Vector3 = v.to_screen(Heist3D.p3(p, 1.0))
			if s.z > 0.0 and absf(s.x - v.rect.get_center().x) < v.rect.size.x * 0.35:
				continue          # in plain view: you can see them walking
		best = p
		best_d = d
	if best != null:
		sound_caption("steps", best)


func _draw_sound_caps() -> void:
	var now := Gfx.now()
	_caps = _caps.filter(func(c): return now - float(c[2]) < CAP_S)
	if _caps.is_empty():
		return
	var v = game.local_view()
	var y := H - 92.0
	for i in range(_caps.size() - 1, -1, -1):
		var c: Array = _caps[i]
		var age := now - float(c[2])
		var a := clampf(age / 0.12, 0.0, 1.0) * clampf((CAP_S - age) / 0.4, 0.0, 1.0)
		var txt: String = c[0]
		# where from: ahead, left, right or behind (through the view's own projection)
		var dir := ""
		if c[1] != null and v != null and v.get("cam") != null:
			var s: Vector3 = v.to_screen(Heist3D.p3(c[1], 1.0))
			var cx: float = v.rect.get_center().x
			if s.z < 0.0:
				txt += "  ·  behind you"     # (words, not a down arrow that reads as "below")
			elif absf(s.x - cx) > v.rect.size.x * 0.2:
				dir = "left" if s.x < cx else "right"
		var tw := Gfx.text_w(Gfx.bold(), txt, 13)
		var w := tw + 28.0 + (18.0 if dir != "" else 0.0)
		var r := Rect2(W / 2.0 - w / 2.0, y - 13.0, w, 26.0)
		var alarm: bool = String(c[3]) in CAP_BAD
		Ui.rrect(ci, r, Color(Ui.INK_1, 0.88 * a), 13.0, Color(Gfx.DANGER if alarm else Ui.ACCENT, 0.5 * a), 1.0)
		var tx := r.position.x + 14.0
		if dir != "":
			var ac := Vector2(tx + 5.0, y)
			var ang: float = PI if dir == "left" else 0.0
			Ui.arrow_head(ci, ac, ang, 6.0, Color(Gfx.TEXT, 0.9 * a))
			tx += 18.0
		ci.draw_string(Gfx.bold(), Vector2(tx, y + 4.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Color(Gfx.DANGER.lightened(0.3) if alarm else Gfx.TEXT, a))
		y -= 32.0


## Settings > Comfort > Hold actions: tap to toggle. While a tap holds Use for you, a pill
## under the crosshair says so and how to let go.
func _draw_hold_latch() -> void:
	var key := GameSettings.inst().hint("p1_use")
	var txt := "Holding"
	var tail := "Tap %s to let go" % key if key != "" else "Tap Use to let go"
	var f := Gfx.bold()
	var w := Gfx.text_w(f, txt, 13) + 14.0 + Gfx.text_w(Gfx.font(), tail, 12) + 30.0
	var r := Rect2(W / 2.0 - w / 2.0, H / 2.0 + 58.0, w, 26.0)
	var p := 0.5 + 0.5 * sin(Gfx.now() * 4.0) if not Ui.calm_motion else 1.0
	Ui.rrect(ci, r, Color(Ui.INK_1, 0.86), 13.0, Color(Ui.ACCENT, 0.45 + 0.35 * p), 1.0)
	ci.draw_string(f, Vector2(r.position.x + 15.0, r.position.y + 18.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Ui.ACCENT_HI)
	ci.draw_string(Gfx.font(), Vector2(r.position.x + 15.0 + Gfx.text_w(f, txt, 13) + 14.0, r.position.y + 18.0), tail,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)


const SHUT := 0.1           # s: the tablet's and the ping wheel's exit
var _tab_was := false
var _tab_shut_at := -10.0
var _wheel_was := false
var _wheel_open_at := -10.0
var _wheel_shut_at := -10.0
var _wheel_pick := -1
var _emote_was := false
var _emote_open_at := -10.0
var _emote_shut_at := -10.0
var _emote_pick := -1


func _draw_fast(t: float) -> void:
	var st: String = game.state_name()
	if st == "PLAYING":
		for v in game.views:
			if v.active and v.actor:
				_draw_view_overlay_fast(v, t)
		_draw_police(t)
		var cf = game.get("confirm")
		if game.get("pause_open") != true and (cf == null or cf.is_empty()):
			_draw_go_banner(t)     # (never a ghost "GO" behind the pause menu)
		if game.lockpick != null:
			_draw_lockpick(t, game.lockpick)
		if game.get("keypad_open") == true:
			_draw_keypad(t)
		_watch_steps()
		if not _caps.is_empty():
			_draw_sound_caps()
		if GameSettings.inst().use_toggle.latched and game.lockpick == null:
			_draw_hold_latch()
		# the tablet and the ping wheel snap open and close (a short exit after the game shuts
		# them: display only, ~0.1 s)
		var now := Gfx.now()
		var tab_on: bool = game.get("tablet_up") == true
		if not tab_on and _tab_was:
			_tab_shut_at = now
			_modal_t0("tablet", false)     # (the next open plays its entrance again)
		_tab_was = tab_on
		if game.level != null and game.level.rush:
			pass      # (its own map: scripts/rush_ui.gd; this one would show a guard where everybody is)
		elif tab_on:
			_draw_tablet(t)
		elif now - _tab_shut_at < SHUT and not Ui.calm_motion and not Ui.lite:
			_draw_tablet(t, 1.0 - Ui.ease_out((now - _tab_shut_at) / SHUT))
		var wheel_on: bool = game.ping_wheel
		if wheel_on and not _wheel_was:
			_wheel_open_at = now
		elif not wheel_on and _wheel_was:
			_wheel_shut_at = now
		_wheel_was = wheel_on
		if wheel_on:
			_wheel_pick = game.ping_choice()
			_draw_ping_wheel(t)
		elif now - _wheel_shut_at < SHUT and not Ui.calm_motion and not Ui.lite:
			_draw_ping_wheel(t, 1.0 - Ui.ease_out((now - _wheel_shut_at) / SHUT))
		var em_on: bool = game.get("emote_wheel") == true
		if em_on and not _emote_was:
			_emote_open_at = now
		elif not em_on and _emote_was:
			_emote_shut_at = now
		_emote_was = em_on
		if em_on:
			_emote_pick = game.emote_choice()
			_draw_emote_wheel(t)
		elif now - _emote_shut_at < SHUT and not Ui.calm_motion and not Ui.lite:
			_draw_emote_wheel(t, 1.0 - Ui.ease_out((now - _emote_shut_at) / SHUT))
	if st != "PLAYING":     # (leaving play with the tablet or wheel up: no exit flash on the way back)
		_tab_was = false
		_wheel_was = false
		_emote_was = false
		_modal_t0("tablet", false)
	if st == "REWIND":
		_draw_rewind(t)
		if not _caps.is_empty():
			_draw_sound_caps()      # ("Time rewinds")
	_draw_spotted(t)
	_draw_transition(t)
	if st != "TITLE":
		fx.draw(ci)
	if st != "TITLE" and st != "LOBBY":
		_draw_pause(t)
	_draw_confirm(t)
	NetHud.draw(ci, game, W, H)       # online: reconnecting, watching (drop-in), held seats (net_hud.gd)
	if game.dealing != "" and game.curtain == null:
		# the host is proving a fresh job (the solver plays it on a worker thread)
		var r := Rect2(W / 2.0 - 240, H / 2.0 - 48, 480, 96)
		Ui.panel(ci, r, 1, 1.0, Gfx.GOLD)
		Ui.spinner(ci, r.position + Vector2(40, 40), 12.0, 1.0, 3.0)
		ci.draw_string(Gfx.heading(), r.position + Vector2(72, 37), String(game.dealing).rstrip(".…") + "…", HORIZONTAL_ALIGNMENT_LEFT,
			r.size.x - 90, 16, Gfx.TEXT)
		ci.draw_string(Gfx.font(), r.position + Vector2(72, 56), "Checking the plans hold up", HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Gfx.TEXT_DIM.lightened(0.1))
		Ui.key_hint(ci, r.position + Vector2(72, 82), "ESC", "Cancel", 12)


# ---------------------------------------------------------------- pause menu & confirm

## Online: the host started the loop from the briefing; the crew sees it coming (net.gd
## GO_COUNT): "Starting in 3…" over the map, under the top bar. The briefing stays readable.
func _draw_go_count() -> void:
	var at: float = game.get("go_count_at") if game.get("go_count_at") != null else -1.0
	var left := at - Gfx.now()
	if at < 0.0 or left <= -0.2:
		return
	var n := maxi(ceili(left), 1)
	var s := "Starting in %d…" % n
	var cx := W / 2.0 if Ui.compact else (414.0 + W) / 2.0
	var y := 104.0 if not Ui.compact else H - 92.0
	if not Ui.compact and game.get("modes") != null:
		# clear of the Mastery card (top right): in the map's gap left of it, else under it
		var mr: Rect2 = ModesHud.briefing_rect(game)
		var pw := Gfx.text_w(Gfx.bold(), "Starting in 3…", 20) + 60.0
		var gap0 := 434.0
		if mr.position.x - 12.0 - gap0 >= pw:
			cx = (gap0 + mr.position.x - 12.0) / 2.0
		else:
			cx = mr.get_center().x
			y = mr.end.y + 34.0
	var k := 1.0 + 0.06 * Ui.bump(1.0 - fmod(maxf(left, 0.0), 1.0), 0.25)
	Ui.scale_at(ci, Vector2(cx, y), k)
	var r := Gfx.pill(ci, Vector2(cx, y), s, 20, Color(Ui.INK_1, 0.94), Gfx.GOLD, 18.0)
	ci.draw_set_transform(Vector2.ZERO)
	# the second running down: a thin bar under it
	var f := clampf(left - floorf(left), 0.0, 1.0) if left > 0.0 else 0.0
	Ui.rrect(ci, Rect2(r.position.x + 18, r.end.y + 6, (r.size.x - 36) * f, 3), Color(Gfx.GOLD, 0.8), 1.5)


func _draw_pause(t: float) -> void:
	if game.get("pause_open") != true or settings_open():
		_modal_t0("pause", false)
		_pause_anchor = Vector2.INF
		_mhits.erase("pause")
		return
	var items: Array = game.pause_items()
	var online: bool = game.net.active and game.state_name() == "PLAYING"
	var top := 112.0 if online else 90.0          # online: the live badge gets its own line under the title
	# why the game paused by itself (a controller went, the window lost focus...): a line under it
	var why: String = String(game.get("pause_note")) if game.get("pause_note") != null else ""
	var note_w := 324.0 if not Ui.compact else minf(620.0, W - 40.0) - 56.0
	var note_h := 0.0
	if why != "":
		note_h = Gfx.font().get_multiline_string_size(why, HORIZONTAL_ALIGNMENT_LEFT, note_w, 13).y + 8.0
		top += note_h
	var r := Rect2(W / 2.0 - 190, H / 2.0 - (top + 54 + items.size() * 42) / 2.0, 380, top + 54 + items.size() * 42)
	# a phone: the rows in two columns, each a 44 px button, so the menu fits a 360 px screen
	var cols := 2 if Ui.compact else 1
	var rstep := 50.0 if Ui.compact else 42.0
	if Ui.compact:
		var pw := minf(620.0, W - 40.0)
		var ph := top + ceili(items.size() / 2.0) * rstep + 52.0
		r = Rect2(W / 2.0 - pw / 2.0, maxf(8.0, H / 2.0 - ph / 2.0), pw, ph)
	var a := _modal_panel("pause", r, Gfx.GOLD)
	var eb := _level_title().to_upper()
	if game.state_name() in ["PLAYING", "BRIEFING", "FAILED"]:
		eb += "  ·  LOOP %d" % game.loop_no if not game.level.rush else "  ·  THE RUSH" if not RushHeist.on(game.level) else "  ·  HEIST"
	Ui.eyebrow(ci, r.position + Vector2(28, 34), eb, Color(Gfx.GOLD, 0.85 * a))
	Ui.display(ci, r.position + Vector2(27, 66), "Paused", 32, Color(Gfx.TEXT, a))
	if online:
		var sub := "THE LOOP KEEPS RUNNING ONLINE"
		Ui.badge(ci, Vector2(r.position.x + 28 + Ui.badge_w(sub, 11) / 2.0, r.position.y + 88), sub, Gfx.GOLD, 11, 8.0, a)
	if why != "":
		ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 28, r.position.y + top - note_h - 2.0), why,
			HORIZONTAL_ALIGNMENT_LEFT, note_w, 13, -1, Color(Gfx.TEXT_DIM.lightened(0.2), a))
	var hits: Array = []
	for i in items.size():
		var it: Array = items[i]
		var y: float = r.position.y + top + (i / cols) * rstep
		var sel: bool = i == game.pause_sel
		var k := Ui.glide(["pause", i], 1.0 if sel else 0.0, 22.0)
		var row := Rect2(r.position.x + 14, y, r.size.x - 28, 36)
		if Ui.compact:
			var cw := (r.size.x - 28 - 8) / 2.0
			row = Rect2(r.position.x + 14 + (i % 2) * (cw + 8), y, cw, 44)
		hits.append([row, i])
		var ok: bool = it[2]
		Ui.row_select(ci, row, k * a * (1.0 if ok else 0.45))
		var col: Color = Color(Gfx.TEXT_DIM, 0.9).lerp(Gfx.TEXT, k) if ok else Color(Gfx.TEXT_DIM, 0.55)
		var lx: float = row.position.x + 18 + 4 * k
		if not ok:
			Ui.lock(ci, Vector2(lx + 5, row.get_center().y - 1), 6, Color(Gfx.TEXT_DIM, 0.75 * a))
			lx += 18
		elif not Ui.lite:     # the row's icon, in the HUD's line style (the lite UI: words only)
			Ui.glyph(ci, String(it[0]), Vector2(lx + 7, row.get_center().y), 14.0,
				Color(Color(Gfx.TEXT_DIM, 0.75).lerp(Gfx.GOLD, k), a))
			lx += 24
		var sq := (1.0 + 0.08 * Ui.sel_bump(["pause", i], sel and ok)) * (Ui.press_k(Gfx.now() - _press_at) if sel else 1.0)
		var psc := lerpf(0.96, 1.0, a)      # (inside the panel's own entrance scale)
		var pc := r.get_center()
		var lc := Vector2(lx, row.get_center().y)
		ci.draw_set_transform(pc - pc * psc + lc * psc - lc * psc * sq, 0.0, Vector2(psc * sq, psc * sq))
		if String(it[0]) == "quit":
			col = col.lerp(Gfx.DANGER.lightened(0.25), 0.35)      # (Exit game: a touch of red, as on the Esc menu)
		ci.draw_string(Gfx.heading(), Vector2(lx, row.get_center().y + 6), String(it[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(col, a))
		ci.draw_set_transform(pc - pc * psc, 0.0, Vector2(psc, psc))
		if it[3] != "":
			var note := Ui.cap(String(it[3]))
			ci.draw_string(Gfx.font(), Vector2(row.end.x - 14 - Gfx.text_w(Gfx.font(), note, 12), row.get_center().y + 5), note,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, 0.95 * a))
	_mhits["pause"] = hits
	_mhits["pause_keys"] = Ui.footer(ci, Rect2(r.position.x, r.end.y - 48, r.size.x, 48),
		[["ESC", "Resume"]] if Ui.compact else [["W / S", "Select"], ["ENTER", "Choose"], ["ESC", "Resume"]], a)
	ci.draw_set_transform(Vector2.ZERO)


func _draw_confirm(t: float) -> void:
	var cf = game.get("confirm")
	if cf == null or cf.is_empty():
		_modal_t0("confirm", false)
		_mhits.erase("confirm")
		return
	# the body's paragraphs: the first in TEXT, any after it (a walk-away note) dimmer, 6 px apart
	var paras: PackedStringArray = String(cf["body"]).split("\n", false)
	var bw := 400.0
	var body_h := 0.0
	for i in paras.size():
		body_h += Gfx.font().get_multiline_string_size(paras[i], HORIZONTAL_ALIGNMENT_LEFT, bw, 13).y + (6.0 if i > 0 else 0.0)
	var h := maxf(96.0 + body_h + 20.0 + 48.0, 172.0)
	var r := Rect2(W / 2.0 - 230, H / 2.0 - h / 2.0, 460, h)
	var a := _modal_panel("confirm", r, Gfx.DANGER)
	var yes := String(cf["yes"])
	var eb: String = {"leave": "LEAVE", "quit": "QUIT GAME", "restart": "RESTART"}.get(yes, yes.to_upper())
	Ui.eyebrow(ci, r.position + Vector2(30, 36), eb, Color(Gfx.DANGER.lightened(0.2), 0.95 * a))
	Ui.display(ci, r.position + Vector2(29, 68), String(cf["title"]), 28, Color(Gfx.TEXT, a))
	var y := r.position.y + 96.0
	for i in paras.size():
		var ph := Gfx.font().get_multiline_string_size(paras[i], HORIZONTAL_ALIGNMENT_LEFT, bw, 13).y
		ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 30, y), paras[i], HORIZONTAL_ALIGNMENT_LEFT, bw, 13, -1,
			Color(Gfx.TEXT_DIM.lightened(0.18), a) if i == 0 else Color(Gfx.TEXT_DIM.lightened(0.05), 0.95 * a))
		y += ph + 6.0
	var danger := 0 if yes in ["leave", "quit", "restart"] else -1
	_mhits["confirm"] = Ui.footer(ci, Rect2(r.position.x, r.end.y - 48, r.size.x, 48), [["ENTER", cf["yes"]], ["ESC", "Cancel"]], a, danger)
	ci.draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- top bar

# ---------------------------------------------------------------- mouse (title, pause, confirm, lobby)
# The menus here are drawn immediate-mode: each draw records its rows' rects in _mhits, the
# mouse hovers them (moves the selection, a pointing-hand cursor) and a click acts as the key
# that row answers to (sent as a key event, so the game's own input code does the rest).

var _mhits := {}               # screen -> [[Rect2, data], ...] from the last draw (HUD canvas space)
var _pause_anchor := Vector2.INF   # where the cursor was when the pause menu first saw it
var _hand := false


func _input(event: InputEvent) -> void:
	if game == null or game.level == null:
		return
	if (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]) \
			or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A):
		_press_at = Gfx.now()      # (render only: the press squish on the selected menu row)
		Ui.pressed_at = _press_at  # (and on the focused card, Ui.card)
	if not (event is InputEventMouseMotion or event is InputEventMouseButton):
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or game.get("settings_open") == true or game.intro != null:
		_set_hand(false)
		return
	if game.prog != null and game.prog.ui_blocking():
		return
	var p: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	var screens: Array = _mouse_screens()
	var over = null
	var scr := ""
	for s in screens:
		over = Ui.hit(_mhits.get(s, []), p)
		if over != null:
			scr = s
			break
	_set_hand(over != null)
	if over == null:
		return
	if Touch.on and event is InputEventMouseMotion:
		return      # (a finger has no hover: a drag or a held finger never moves the selection, only a tap)
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	match scr:
		"title":
			if game.menu_sel != int(over):
				game.menu_sel = int(over)
				game._play_ui("ui_hover")
			if click:
				_send_key(KEY_ENTER)
		"jobs":
			if title_sel != int(over):
				title_sel = int(over)
				game._play_ui("ui_hover")
			if click and game.state_name() == "TITLE":
				game.menu_sel = 0
				_send_key(KEY_ENTER)
		"pause":
			# the cursor reappears mid-screen, right over a row, the moment the pause menu opens:
			# hovering takes the selection only once the mouse really moves (8 px), so
			# Esc then Enter still means Resume (it used to open whatever row sat under the cursor)
			if event is InputEventMouseMotion:
				if _pause_anchor == Vector2.INF:
					_pause_anchor = p
				if p.distance_to(_pause_anchor) < 8.0:
					return
				_pause_anchor = Vector2(-1e9, -1e9)     # (moved: hover follows from now on)
			if game.pause_sel != int(over):
				game.pause_sel = int(over)
				game._play_ui("ui_hover")
			if click:
				_send_key(KEY_ENTER)
		"lobby_job":
			if click:
				_send_key(KEY_D if int(over) > 0 else KEY_A)
		_:
			if click and String(over).begins_with("TAB"):     # the phone briefing's Mastery / Loadout tabs
				var tab := int(String(over).substr(3))
				brief_tab = 0 if brief_tab == tab else tab
				game._play_ui("ui_hover")
			elif click:
				_send_key(_key_of(String(over)))
	if click:
		get_viewport().set_input_as_handled()


## Which recorded hit lists are live, topmost first.
func _mouse_screens() -> Array:
	var cf = game.get("confirm")
	if cf != null and not cf.is_empty():
		return ["confirm"]
	if game.get("pause_open") == true:
		return ["pause", "pause_keys"]
	match game.state_name():
		"TITLE": return ["title", "jobs", "title_keys"]
		"LOBBY": return ["lobby_job", "lobby_keys"]
		"BRIEFING", "FAILED", "WON", "OUT_OF_TURNS": return ["card_keys"]
	return []


func _set_hand(on: bool) -> void:
	if on != _hand:
		_hand = on
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if on else Input.CURSOR_ARROW)


static func _key_of(k: String) -> int:
	match k:
		"ENTER": return KEY_ENTER
		"ESC": return KEY_ESCAPE
		"BACKSPACE": return KEY_BACKSPACE
		"W / S", "A / D", "Q / E", "W A S D", "[ ]", "0-9": return -1
	return OS.find_keycode_from_string(k) if k.length() == 1 else -1


func _send_key(kc: int) -> void:
	if kc <= 0:
		return
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = kc as Key
		e.keycode = kc as Key
		e.pressed = down
		Input.parse_input_event(e)


func _level_title() -> String:
	var parts := String(game.level.def["name"]).split(". ")
	return parts[1] if parts.size() > 1 else String(game.level.def["name"])


func _draw_top_bar(t: float) -> void:
	if game.level.rush:      # (the Rush draws its own: money, alarm, time)
		if not Ui.compact and game.state_name() != "BRIEFING":
			Ui.vfade(ci, Rect2(0, 0, W, 84), Color(0, 0, 0, 0.45))
			Ui.eyebrow_over(ci, Vector2(22, 26), ("HEIST" if RushHeist.on(game.level) else String(game.job_label(game.level_index)).to_upper()), Color(Gfx.GOLD, 0.95), 11)
			Ui.display(ci, Vector2(21, 50), _level_title(), 20, Color(Gfx.TEXT, 0.95), true)
		return
	# A light fade from the top edge, the job's name on the left, then two plates of labelled
	# groups: LOOP (2 / 6, a bar with the par marked) | CREW (lettered chips) | ECHOES (a count),
	# and HAUL | POLICE (once called) | TIME LEFT. Every value has a word over it: no cryptic pips.
	Ui.vfade(ci, Rect2(0, 0, W, 84), Color(0, 0, 0, 0.45))
	var st: String = game.state_name()
	var top := 10.0
	var ph := 50.0
	var ey := top + 18.0          # eyebrow baseline
	var vy := top + 41.0          # value baseline
	var pad := 18.0
	var dim := Gfx.TEXT_DIM.lightened(0.12)
	var alarm: bool = game.level.alarm if "alarm" in game.level else false
	var danger_c: Color = Gfx.DANGER.lightened(0.2) if alarm else Gfx.DANGER

	# ---- right plate: haul | police | time left (while rewinding: one REWINDING plate)
	var remaining: int = maxi(game.loop_ticks - game.tick, 0)
	var playing := st == "PLAYING"
	var urgent: bool = remaining < 600 and playing
	var amber: bool = remaining < 1200 and playing and not urgent
	var clock: String = game.fmt_time(remaining + 59)
	var police: int = game.level.police_ticks if st != "REWIND" else 0
	var hv := Progression.money(haul())
	var carried := _carried_value()
	var cs := "+%s carried" % Progression.money(carried)
	var hw := maxf(Gfx.text_w(Gfx.display(), hv, 22), Ui.eyebrow_w("HAUL", 11))
	if Ui.compact:      # (a phone: the carrying card says it; the plate needs the room)
		carried = 0
	if carried > 0:     # what you hold sits beside the banked value, dimmer (not counted until it's out)
		hw = maxf(Ui.eyebrow_w("HAUL", 11), Gfx.text_w(Gfx.display(), hv, 22) + 8.0 + Gfx.text_w(Gfx.font(), cs, 12))
	var pw := maxf(Gfx.text_w(Gfx.display(), game.fmt_time(police + 59), 22), Ui.eyebrow_w("POLICE", 11) + 14) if police > 0 else 0.0
	var tw := maxf(Gfx.text_w(Gfx.display(), "0:00", 26), Ui.eyebrow_w("TIME LEFT", 11))
	var rw := pad + hw + pad * 2 + tw + pad + ((pw + pad * 2) if police > 0 else 0.0)
	if st == "REWIND":
		rw = pad * 2 + maxf(Ui.eyebrow_w("REWINDING", 11), 120.0)
	var rp := Rect2(W - EDGE - rw, top, rw, ph)
	var tz := touch_zones()
	if not tz.is_empty() and st == "PLAYING":      # a phone: inside the touch layout's top band (the rare buttons' corner is theirs)
		rp.position.x = (tz["top"] as Rect2).end.x - rw
	var x := rp.position.x + pad
	if st == "REWIND":
		_bar_plate(rp, Gfx.GHOST_TINT)
		Ui.eyebrow(ci, Vector2(x, ey), "REWINDING", Color(Gfx.GHOST_TINT, 0.95), 11)
		var since: float = t - game.fx_card_at
		Ui.meter(ci, Rect2(x, vy - 6, rw - pad * 2, 4), clampf(since / 1.6, 0.0, 1.0), Gfx.GHOST_TINT, Color(1, 1, 1, 0.08))
	else:
		_bar_plate(rp, danger_c if urgent or police > 0 else (Gfx.GOLD if amber else Color(0, 0, 0, 0)))
		var hb := heartbeat(remaining) if urgent else 0.0
		if hb > 0.0 and not Gfx.calm_fx:     # the heartbeat: the plate flushes red on each beat
			Ui.rrect(ci, rp, Color(danger_c, 0.16 * hb), Ui.R_LG, Color(danger_c.lightened(0.2), 0.5 * hb), 1)
		Ui.eyebrow(ci, Vector2(x, ey), "HAUL", dim, 11)
		# loot in: the banked figure counts up and squashes; what you carry lands with a pop
		fx.haul_anchor = Vector2(x + 16, vy - 8)
		var hs := fx.since("haul")
		var shown := hv
		if hs < 0.6:
			shown = Progression.money(roundi(lerpf(float(fx.value("haul_from", haul())), float(haul()), Ui.ease_out(hs / 0.45))))
		var hsq := 1.0 + 0.22 * Ui.bump(hs, 0.36)
		var did := Ui.scale_at(ci, Vector2(x, vy - 8), hsq)
		Ui.display(ci, Vector2(x, vy), shown, 22, Gfx.GOLD.lerp(Color(1, 0.95, 0.8), clampf(1.0 - hs / 0.4, 0.0, 1.0)), true)
		Ui.unscale(ci, did)
		var in_flight: bool = fx.since("pickup") < HudFx.FLY and fx.since("carry_land") > fx.since("pickup")
		if carried > 0 and not in_flight:
			var cl := fx.since("carry_land")
			var cx0 := x + Gfx.text_w(Gfx.display(), hv, 22) + 8.0
			var did2 := Ui.scale_at(ci, Vector2(cx0, vy - 6), 1.0 + 0.32 * Ui.bump(cl, 0.34))
			ci.draw_string(Gfx.font(), Vector2(cx0, vy - 2), cs, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Color(dim, 0.95).lerp(Gfx.GOLD.lightened(0.2), clampf(1.0 - cl / 0.6, 0.0, 1.0)))
			Ui.unscale(ci, did2)
		x += hw + pad
		_bar_sep(x, top)
		x += pad
		if police > 0:
			var red := fmod(t, 0.8) < 0.4 or Gfx.calm_fx or t - _police_at > 3.0     # strobe 3 s, then steady
			var pc := danger_c if red else Color(0.35, 0.5, 1.0)
			ci.draw_circle(Vector2(x + 4, ey - 4), 5.5, Color(1, 1, 1, 0.85))     # a light ring: reads on a red scene
			ci.draw_circle(Vector2(x + 4, ey - 4), 4.0, pc)
			Ui.eyebrow(ci, Vector2(x + 14, ey), "POLICE", Color(0.98, 0.55, 0.55), 11)
			Ui.display(ci, Vector2(x, vy), game.fmt_time(police + 59), 22, Gfx.TEXT, true)
			x += pw + pad
			_bar_sep(x, top)
			x += pad
		# the last 20 s: amber; the last 10: it warms through to red and the plate beats like a
		# heart (lub-dub on every second, stronger towards zero). Reduce motion: no size change;
		# Reduce flashing: no plate pulse (the colours still say it).
		var tcol: Color = Gfx.GOLD.lerp(danger_c, clampf((600.0 - remaining) / 150.0, 0.0, 1.0)) if urgent \
			else (Gfx.GOLD if amber else Gfx.TEXT)
		Ui.eyebrow(ci, Vector2(x, ey), "TIME LEFT", Color(danger_c, 0.95) if urgent else dim, 11)
		var tdid := Ui.scale_at(ci, Vector2(x + tw * 0.5, vy - 9), 1.0 + (0.0 if Ui.calm_motion else 0.13 * hb))
		Ui.display(ci, Vector2(x, vy + 1), clock, 26, tcol.lerp(Color(1, 0.9, 0.88), 0.35 * hb), true)
		Ui.unscale(ci, tdid)
		var frac := 1.0 - float(game.tick) / maxf(game.loop_ticks, 1)
		Ui.meter(ci, Rect2(rp.position.x + 14, rp.end.y - 6, rp.size.x - 28, 2), frac,
			danger_c if urgent else Color(Gfx.GOLD, 0.8), Color(1, 1, 1, 0.06))
	if police > 0 and _police_at < 0.0:
		_police_at = t
	elif police <= 0:
		_police_at = -1.0

	# ---- centre plate: loop | crew | echoes
	var max_loops: int = game.max_loops()
	var par: int = game.par()
	var lw := 104.0 if Ui.compact else 168.0
	var chip := 22.0
	var cuffs: bool = game.lives.any(func(a): return a.cuffed)
	var cgap := 8.0 if cuffs or playing else 6.0
	var crew_w := maxf(game.lives.size() * (chip + cgap) - cgap, Ui.eyebrow_w("CREW", 11))
	var n_echo: int = game.ghosts.size()
	var echo_w := maxf(Ui.eyebrow_w("ECHOES", 11), 18.0 + 8.0 + Gfx.text_w(Gfx.display(), "×%d" % n_echo, 22))
	var cw := pad + lw + pad * 2 + crew_w + pad + ((pad * 2 + echo_w) if n_echo > 0 else 0.0)
	var left_x := 0.0
	if not tz.is_empty():
		left_x = (tz["top"] as Rect2).position.x - 24.0
		if cw > rp.position.x - 16.0 - left_x - 24.0:     # a narrow phone: a shorter loop bar, then no echo count
			lw = 56.0
			cw = pad + lw + pad * 2 + crew_w + pad + ((pad * 2 + echo_w) if n_echo > 0 else 0.0)
		if cw > rp.position.x - 16.0 - left_x - 24.0:
			n_echo = 0
			cw = pad + lw + pad * 2 + crew_w + pad
	# the job title on the left: fitted to the room left of the centre plate (never under it)
	var label: String = "HEIST" if RushHeist.on(game.level) else game.job_label(game.level_index).to_upper()
	var title := _level_title()
	var room := rp.position.x - 16.0 - cw - 24.0 - 22.0
	var tfs := 20
	while tfs > 16 and Gfx.text_w(Gfx.display(), title, tfs) > room:
		tfs -= 1
	title = Ui.fit(Gfx.display(), title, tfs, room)
	var title_end := 22.0 + maxf(Gfx.text_w(Gfx.display(), title, tfs), Ui.eyebrow_w(label, 11))
	if Ui.compact:      # a phone: no job title (the briefing card names it); the plates need the room
		if st == "BRIEFING":
			return        # (the card shows the loop and the crew; only the clock plate stays)
		title_end = left_x
	elif st == "BRIEFING":
		title_end = 420.0         # (the briefing card says it all, under where the title sits)
	else:
		Ui.eyebrow_over(ci, Vector2(22, 26), label, Color(Gfx.GOLD, 0.95), 11)
		Ui.display(ci, Vector2(21, 50), title, tfs, Color(Gfx.TEXT, 0.95), true)
	var cx0 := clampf((W - cw) / 2.0, title_end + 24.0, maxf(rp.position.x - 16.0 - cw, title_end + 24.0))
	var cp := Rect2(cx0, top, cw, ph)
	_bar_plate(cp, Color(0, 0, 0, 0))
	x = cp.position.x + pad
	var final: bool = game.loop_no >= max_loops and st in ["PLAYING", "BRIEFING"]
	Ui.eyebrow(ci, Vector2(x, ey), "LOOP", dim, 11)
	var big := str(game.loop_no)
	Ui.display(ci, Vector2(x, vy), big, 22, Gfx.DANGER.lightened(0.15) if final else Gfx.TEXT, true)
	var bw := Gfx.text_w(Gfx.display(), big, 22)
	var of := "/ %d" % max_loops
	ci.draw_string(Gfx.heading(), Vector2(x + bw + 5, vy), of, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(dim, 0.9))
	var vw := bw + 5 + Gfx.text_w(Gfx.heading(), of, 15)
	# the loops as one bar: gold up to par, amber-red past it; the par marked and labelled
	var bar := Rect2(x + vw + 14, vy - 8, lw - vw - 14, 6)
	_loop_bar(bar)
	var px: float = bar.position.x + bar.size.x * par / maxf(max_loops, 1)
	var ps := "FINAL LOOP" if final else "PAR %d" % par
	var plx := clampf(px - Ui.eyebrow_w(ps, 11) / 2.0, x + Ui.eyebrow_w("LOOP", 11) + 12, bar.end.x - Ui.eyebrow_w(ps, 11))
	if final:
		plx = bar.end.x - Ui.eyebrow_w(ps, 11)
	if lw >= 100.0 or final:      # (a narrow phone's short bar: the marker alone, no PAR words over it)
		Ui.eyebrow(ci, Vector2(plx, ey), ps, Gfx.DANGER.lightened(0.25) if final else dim, 11)
	x += lw + pad
	_bar_sep(x, top)
	x += pad
	Ui.eyebrow(ci, Vector2(x, ey), "CREW", dim, 11)
	_draw_crew_row(Vector2(x + chip / 2.0, vy - 7), chip, cgap)
	x += crew_w + pad
	if n_echo > 0:
		_bar_sep(x, top)
		x += pad
		Ui.eyebrow(ci, Vector2(x, ey), "ECHOES", dim, 11)
		# a loop starts: the echoes join with a pop and a ring of their colour
		var es := fx.since("echoes") - 0.25
		var gc := Vector2(x + 9, vy - 7)
		if es > 0.0 and es < 0.6:
			var e := Ui.ease_out(es / 0.6)
			ci.draw_arc(gc, 9.0 + 16.0 * e, 0, TAU, 28, Color(Gfx.GHOST_TINT, 0.7 * (1.0 - e)), 2.0, true)
		var did := Ui.scale_at(ci, gc, 1.0 + 0.45 * Ui.bump(es, 0.4))
		Ui.echo_glyph(ci, gc, 16, Gfx.GHOST_TINT)
		Ui.unscale(ci, did)
		did = Ui.scale_at(ci, Vector2(x + 26, vy - 8), 1.0 + 0.25 * Ui.bump(es - 0.05, 0.4))
		Ui.display(ci, Vector2(x + 26, vy), "×%d" % n_echo, 22, Gfx.TEXT.lerp(Gfx.GHOST_TINT, clampf(1.0 - es / 0.8, 0.0, 1.0) if es > 0.0 else 0.0), true)
		Ui.unscale(ci, did)


var _police_at := -1.0


## The TIME LEFT plate's heartbeat in the last 10 s, 0..1: a lub as each second ticks over
## and a softer dub just after, both stronger as the clock runs out. Render-only.
func heartbeat(remaining: int) -> float:
	if remaining >= 600 or remaining <= 0:
		return 0.0
	var ph := float(59 - (remaining + 59) % 60) / 60.0      # 0 the moment the shown second changes
	var lub := maxf(0.0, 1.0 - ph / 0.13)
	var dub := maxf(0.0, 1.0 - absf(ph - 0.24) / 0.1) * 0.6 if ph > 0.14 else 0.0
	return clampf(maxf(lub, dub) * lerpf(0.55, 1.0, 1.0 - remaining / 600.0), 0.0, 1.0)


## The top bar redraws every frame while the last-10-s heartbeat runs (unless both
## Reduce motion and Reduce flashing leave nothing to move).
func _heart_hot() -> bool:
	var remaining: int = game.loop_ticks - game.tick
	return remaining > 0 and remaining < 600 and not (Ui.calm_motion and Gfx.calm_fx)


## The crew colours at the table, in seat order (the dossier tabs' stripes).
func crew_cols() -> Array:
	var out: Array = []
	for p in game.players:
		out.append(Gfx.PLAYER.get(String(p), Gfx.TEXT))
	return out


## The value of what the local player is carrying (not in the haul until it's out).
func _carried_value() -> int:
	var a: Actor = game.local_view().actor if game.local_view() != null else null
	if a == null or a.held == null:
		return 0
	return int(Level.ITEMS.get(a.held["kind"], {}).get("value", 0)) if not a.held.has("worth") else Rush.worth(a.held)


## A top-bar plate: a soft dark glass panel (tinted when `tint` is set).
func _bar_plate(r: Rect2, tint: Color) -> void:
	Ui.rrect(ci, r, Color(Ui.INK_1, 0.8 if tint.a > 0.0 else 0.66), Ui.R_LG, Color(1, 1, 1, 0.07), 1)
	if tint.a > 0.0:
		Ui.rrect(ci, r, Color(tint, 0.08), Ui.R_LG, Color(tint, 0.45), 1)


func _bar_sep(x: float, top: float) -> void:
	ci.draw_rect(Rect2(x, top + 12, 1, 26), Color(1, 1, 1, 0.1))


## Live crew chips (up to 4), centred on p.y: the seat letter on the player's colour, a green
## tick when done, a red ring when cuffed, dimmed when disconnected. Returns the x after the row.
func _draw_crew_row(p: Vector2, s := 22.0, gap := 6.0) -> float:
	var playing: bool = game.state_name() == "PLAYING"
	for i in game.lives.size():
		var a: Actor = game.lives[i]
		var is_gone: bool = i < game.gone.size() and game.gone[i]
		# caught: the chip shakes once; freed: it pops, the cuffs snap apart and fly off
		var cs := fx.since("cuffed%d" % i)
		var fs := fx.since("freed%d" % i)
		var shake := sin(cs * 50.0) * 3.0 * (1.0 - cs / 0.4) if cs < 0.4 and not Ui.calm_motion else 0.0
		var did := Ui.scale_at(ci, p, 1.0 + 0.4 * Ui.bump(fs, 0.42), Vector2(shake, 0))
		var r := Ui.crew_chip(ci, p, a.player, s, "gone" if is_gone else "live", 0.55 if a.cuffed else 1.0)
		if a.cuffed:     # not colour alone: a ring plus a cuff glyph (two linked rings) on the chip
			Ui.rrect(ci, r.grow(2.0), Color(0, 0, 0, 0), s * 0.36, Gfx.DANGER.lightened(0.15), 2)
			var cc := r.position + Vector2(r.size.x - 3, 3)
			ci.draw_circle(cc, 6.0, Color(0.04, 0.05, 0.07))
			ci.draw_arc(cc + Vector2(-1.8, 0), 2.2, 0, TAU, 12, Color.WHITE, 1.2, true)
			ci.draw_arc(cc + Vector2(1.8, 0), 2.2, 0, TAU, 12, Color.WHITE, 1.2, true)
		Ui.unscale(ci, did)
		if fs < 1.5 and not a.cuffed:
			_freed_fx(r, fs, i)
		if playing and i < game.done.size() and game.done[i]:
			var bc := r.end - Vector2(4, 4)
			ci.draw_circle(bc, 5.0, Color(0.04, 0.05, 0.07))
			ci.draw_circle(bc, 4.0, Gfx.GOOD)
			Ui.check(ci, bc, 2.0, Color(0.04, 0.05, 0.07), 1.4)
		p.x += s + gap
	return p.x


## A crewmate freed, on their crew chip: a green ring bursts out, the two cuff rings break
## and fly apart, sparkles, and a "Freed!" pill pops under the chip (ART_BIBLE §9).
func _freed_fx(r: Rect2, fs: float, i: int) -> void:
	var c := r.get_center()
	var e := Ui.ease_out(clampf(fs / 0.5, 0.0, 1.0))
	if fs < 0.5:
		ci.draw_arc(c, r.size.x * 0.6 + 14.0 * e, 0, TAU, 28, Color(Gfx.GOOD.lightened(0.2), 0.8 * (1.0 - e)), 2.0, true)
		var cc := r.position + Vector2(r.size.x - 3, 3)
		var fly := 0.0 if Ui.calm_motion else 12.0 * e
		for side in [-1.0, 1.0]:      # each half of the cuffs: an open ring spinning away
			var hc: Vector2 = cc + Vector2(side * (1.8 + fly), -fly * 0.6 + (fly * fly) * 0.04)
			var rot: float = side * e * 2.4
			ci.draw_arc(hc, 2.4, rot + 0.6, rot + TAU - 0.6, 10, Color(1, 1, 1, 1.0 - e), 1.3, true)
	if fx.once(["freed", i, fx.at("freed%d" % i)]):
		fx.burst(c, 8, Gfx.GOOD.lightened(0.3), 120.0)
	# the pill: pops in, holds, fades
	var pa := clampf(fs / 0.12, 0.0, 1.0) * clampf((1.5 - fs) / 0.35, 0.0, 1.0)
	var ps := Ui.ease_out_back(clampf(fs / 0.3, 0.0, 1.0), 2.4) if not Ui.calm_motion else 1.0
	var pc := Vector2(c.x, r.end.y + 46.0 - (0.0 if Ui.calm_motion else 4.0 * e))     # (under the compass strip)
	var did := Ui.scale_at(ci, pc, maxf(ps, 0.01))
	var tw := Gfx.text_w(Gfx.bold(), "Freed!", 12) + 16.0
	Ui.rrect(ci, Rect2(pc - Vector2(tw / 2.0, 10), Vector2(tw, 20)), Color(Gfx.GOOD, 0.95 * pa), 10.0)
	Gfx.text_c(ci, Gfx.bold(), pc + Vector2(0, -0.5), "Freed!", 12, Color(0.03, 0.08, 0.05, pa))
	Ui.unscale(ci, did)


## "End loop" vote during a loop: how many live players pressed Enter.
func _draw_vote(t: float) -> void:
	if game.net.active and Time.get_ticks_msec() - game.net.last_bundle_ms > 1000:
		var who: Array = game.net.waiting_for()
		var msg := "Waiting for %s…" % ", ".join(who) if not who.is_empty() else "Waiting for the host…"
		# under the right plate of the top bar: never over the objective or the compass
		var ww := Gfx.text_w(Gfx.font(), msg, 13) + 18.0
		Gfx.pill(ci, Vector2(W - EDGE - ww / 2.0, 82), msg, 13, Color(Ui.INK_1, 0.85), Gfx.GOLD, 9)
	if not _vote_shown() or game.get("keypad_open") == true or game.lockpick != null:
		return
	var voters: Array = game.voters()
	var me: int = game.players.find(Gfx.SEATS[game.net.local_idx])
	var mine: bool = me >= 0 and me < game.done.size() and game.done[me]
	var voter: bool = voters.has(me)      # (voters() lists seats, not actors)
	var n_done: int = game.votes_done()
	var passed: bool = game.vote_passed()
	var txt := "Ending loop…" if passed else ("%d of %d done" % [n_done, voters.size()] if n_done > 0 or not voter else "")
	if not voter and not passed:
		txt = "Your crew decides  ·  " + txt
	var key := GameSettings.inst().hint("p1_done")     # (the rebindable "I'm done" key: G / RB by default)
	var cap := "Not done" if mine else "I'm done"
	if game.level != null and game.level.rush:
		cap = "Play on" if mine else "Give up"
		if passed:
			txt = "Giving up…"
		elif n_done > 0:
			txt = "%d of %d want to give up" % [n_done, voters.size()]
			if not voter:
				txt = "Your crew decides  ·  " + txt
	var tw := Gfx.text_w(Gfx.bold(), txt, 12) if txt != "" else 0.0
	var kw := Ui.key_hint_w(key, cap, 12) if voter and not passed else 0.0
	var pw := 16.0 + tw + (18.0 if tw > 0.0 and kw > 0.0 else 0.0) + kw + 16.0
	# bottom-right corner above the timeline (the centre is where your mittens hold things)
	var pr := Rect2(W - EDGE - pw, H - 82.0, pw, 34.0)
	if Ui.compact:      # a phone: right of the centre, above the prompt (the corner is the touch buttons')
		if game.pause_open or not game.confirm.is_empty():
			return        # (under a menu card it would peek out below it)
		var vz: Rect2 = touch_zones().get("vote", Rect2(W / 2.0 - 130, 140, 260, 34))
		pr = Rect2(vz.get_center().x - pw / 2.0, vz.position.y, pw, 34.0)
	var bar := _controls_bar(Rect2(0, 0, W, H))
	if bar.size.x > 0.0 and pr.position.x < bar.end.x + 6.0:
		pr.position.y = bar.position.y - 42.0
	Ui.rrect(ci, pr, Color(Gfx.GOOD, 0.15) if passed else Color(Ui.INK_1, 0.82), 17,
		Color(Gfx.GOOD, 0.5) if mine or passed else Color(1, 1, 1, 0.1), 1)
	var by := Ui.hint_baseline(pr.get_center().y)
	var lx := pr.position.x + 16
	if tw > 0.0:
		ci.draw_string(Gfx.bold(), Vector2(lx, by), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.GOOD if mine or passed else Gfx.TEXT)
		lx += tw
		if kw > 0.0:
			ci.draw_rect(Rect2(lx + 9, pr.position.y + 9, 1, 16), Color(1, 1, 1, 0.14))
			lx += 18
	if kw > 0.0:
		Ui.key_hint(ci, Vector2(lx, by), key, cap, 12)


func _vote_shown() -> bool:
	var voters: Array = game.voters()
	# (a phone has its own Done button: the strip comes up once somebody has pressed it)
	return not (voters.is_empty() or (game.lives.size() < 2 or Ui.compact) and game.votes_done() == 0)


## First-loop controls hint opacity (fades out after ~12 s).
func _hints_k() -> float:
	if game.lockpick != null or game.get("keypad_open") == true or game.get("tablet_up") == true or (game.get("ping_wheel") == true or game.get("emote_wheel") == true):
		return 0.0
	var show := 1.0 if game.loop_no == 1 else 0.0
	return show * clampf((14.0 * 60.0 - game.tick) / 120.0, 0.0, 1.0)


## The bottom HUD never overlaps: timeline (616..636) at the bottom; above it the
## carried-item chip (bottom-left), the first-loop controls bar (centre, 576..600) and the
## "DONE" vote pill (bottom-right; it moves above the controls bar if they would touch).


## Bonus valuables carried out + coins (the main loot is added when you escape).
func haul() -> int:
	return game.level.haul + game.level.coins_taken * 10


# ---------------------------------------------------------------- timeline

func _draw_timeline(t: float) -> void:
	if game.level.rush:
		return      # (no loops, no time limit)
	if game.get("tablet_up") == true:
		return      # (under the tablet: nothing pokes out below its bezel)
	if game.state_name() == "BRIEFING" and game.recordings.is_empty():
		return      # loop 1's briefing: no echoes yet, nothing to show
	var tw := minf(960.0, W - 240.0) if Ui.compact else 960.0     # (a phone: clear of the touch buttons)
	# touch: above the safe area's bottom (the home bar, Android's gesture bar: Touch.insets)
	var bi := float(Touch.insets()[3]) if Touch.on else 0.0
	var r := Rect2(W / 2.0 - tw / 2.0, H - bi - 30, tw, 20)
	var bar := Rect2(r.position.x + 72, r.position.y + 4, r.size.x - 72, 10)
	# up to 4 rows (one per seat: its latest echo bright, older ones fainter); taller with more
	var seats: Array = []
	for rec in game.recordings:
		if not seats.has(rec["player"]):
			seats.append(rec["player"])
	var rows: int = clampi(seats.size(), 1, 4)
	bar.size.y = maxf(10.0, rows * 4.0)
	bar.position.y = H - bi - 16 - bar.size.y
	Ui.vfade(ci, Rect2(0, H - bi - 64, W, 64 + bi), Color(0, 0, 0, 0.55), true)
	Ui.rrect(ci, Rect2(r.position.x - 10, bar.position.y - 6, 78, bar.size.y + 12), Color(Ui.INK_1, 0.6), 6)
	Ui.eyebrow(ci, Vector2(r.position.x, bar.get_center().y + 4), "TIMELINE", Gfx.TEXT_DIM.lightened(0.15))
	Ui.rrect(ci, bar.grow(2), Color(0, 0, 0, 0.5), 5, Color(1, 1, 1, 0.06), 1)
	var loop: float = maxf(game.loop_ticks, 1)
	for s in range(0, int(loop / 60.0) + 1, 5):
		var x := bar.position.x + bar.size.x * (s * 60.0 / loop)
		ci.draw_rect(Rect2(x, bar.end.y + 3, 1, 3), Color(1, 1, 1, 0.2))
	var end_s: String = game.fmt_time(int(loop))
	ci.draw_string(Gfx.font(), Vector2(bar.end.x + 8, bar.get_center().y + 4), end_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		Color(Gfx.TEXT_DIM.lightened(0.1), 0.9))
	var row_h := bar.size.y / rows
	var latest := {}
	for i in game.recordings.size():
		latest[game.recordings[i]["player"]] = i
	for i in game.recordings.size():
		var rec: Dictionary = game.recordings[i]
		var row := mini(seats.find(rec["player"]), 3)
		var fresh: bool = latest[rec["player"]] == i
		var c: Color = Gfx.PLAYER[rec["player"]]
		var y: float = bar.position.y + row_h * row
		var path: PackedVector2Array = rec["path"]
		var end_x := bar.size.x * (minf(path.size(), loop) / loop)
		ci.draw_rect(Rect2(bar.position.x, y + 1, end_x, maxf(row_h - 2.0, 1.0)), Color(c, 0.24 if fresh else 0.1))
		for m in rec["marks"]:
			var x := bar.position.x + bar.size.x * (float(m["tick"]) / loop)
			var passed: bool = game.state_name() == "PLAYING" and m["tick"] < game.tick
			ci.draw_rect(Rect2(x - 1, y, 2, row_h), Color(c, (0.4 if passed else 1.0) * (1.0 if fresh else 0.4)))
	for i in game.cur.size():
		for m in game.cur[i]["marks"]:
			var x := bar.position.x + bar.size.x * (float(m["tick"]) / loop)
			ci.draw_rect(Rect2(x - 1, bar.position.y - 2, 2, bar.size.y + 4), Color(game.lives[i].color, 0.9))
	var px: float = bar.position.x + bar.size.x * (game.tick / loop)
	ci.draw_rect(Rect2(bar.position.x, bar.position.y, px - bar.position.x, bar.size.y), Color(1, 1, 1, 0.05))
	var ph := Rect2(px - 1.5, bar.position.y - 4, 3, bar.size.y + 8)
	Ui.glow(ci, ph, 1.5, Color(1, 1, 1, 0.4), 6.0)
	Ui.rrect(ci, ph, Color.WHITE, 1.5)


# ---------------------------------------------------------------- feed & minimap

## Where the event feed's chips were last drawn (empty: none showing). The phone's move
## stick (touch_controls.gd) keeps its faint home ring off them and draws its live ring
## on a solid disc, so the stick never reads as being behind the feed.
var feed_box := Rect2()


func _draw_feed(t: float) -> void:
	feed_box = Rect2()
	var y := 106.0 if ModesHud._active(game) and game.state_name() != "BRIEFING" else 76.0     # under the top bar (and a mode chip)
	if Ui.compact:
		y = maxf(y, 146.0)      # a phone: under the kit tiles and the corner buttons
	elif game.get("guide") != null and game.guide.active:
		y = maxf(y, 126.0)      # (under the guide's Skip button and step dots)
	var f := Gfx.font()
	var live: Array = []          # the 3 newest (newest on top), gone after 4 s (5 s for alarms)
	for e in game.feed:
		var life := 5.0 if e["color"] == Gfx.DANGER else 4.0
		if t - float(e["time"]) <= life:
			live.append(e)
	var shown := live.slice(0, 3)
	# chips stop short of the compass strip (centred under the top bar) on a wide screen
	var max_w := maxf(260.0, W / 2.0 - COMPASS_HALF - 8.0 - 14.0 - EDGE) if not Ui.compact else W * 0.5
	for i in shown.size():
		var e: Dictionary = shown[i]
		var life := 5.0 if e["color"] == Gfx.DANGER else 4.0
		var age: float = t - e["time"]
		var a := clampf(life - age, 0.0, 1.0) * Ui.ease_out(age / Ui.FAST)
		if i == 0 and shown.size() > 1:
			a *= clampf((age - 0.06) / 0.12, 0.0, 1.0)     # the newest waits for the others to slide down
		var dx := (1.0 - Ui.ease_out(age / Ui.MED)) * -18.0
		var s: String = e["text"]
		var lines := _feed_lines(f, s, max_w - 38.0)     # a long line wraps: never under the compass strip
		var w := 0.0
		for ln in lines:
			w = maxf(w, Gfx.text_w(f, ln, 12) + 38)
		var gy := Ui.glide(["feed", e["time"], s], y, 30.0)     # older chips slide down, not jump
		var r := Rect2(EDGE + dx, gy, w, 24 + 16 * (lines.size() - 1))
		if a > 0.05:
			feed_box = r if feed_box.size == Vector2.ZERO else feed_box.merge(r)
		Ui.rrect(ci, r, Color(Ui.INK_1, 0.8 * a), 6, Color(1, 1, 1, 0.06 * a), 1)
		Ui.hfade(ci, Rect2(r.position, Vector2(minf(w * 0.5, 90), r.size.y)), Color(e["color"], 0.12 * a))
		var dc: Color = e["color"]
		if dc == Gfx.DANGER:
			ci.draw_circle(r.position + Vector2(12, 12), 4.5, Color(1, 1, 1, 0.8 * a))
			dc = Gfx.DANGER.lightened(0.1)
		ci.draw_circle(r.position + Vector2(12, 12), 3.0, Color(dc, a))
		for li in lines.size():
			ci.draw_string(f, r.position + Vector2(24, 16 + 16 * li), lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT, a))
		y += 32 + 16 * (lines.size() - 1)     # S2 between feed chips


## A feed line broken into lines no wider than `mw` px (12 px text), at most 3.
func _feed_lines(f: Font, s: String, mw: float) -> Array:
	if Gfx.text_w(f, s, 12) <= mw:
		return [s]
	var out: Array = []
	var cur := ""
	for word in s.split(" "):
		var t := word if cur == "" else cur + " " + word
		if cur != "" and Gfx.text_w(f, t, 12) > mw:
			out.append(cur)
			cur = word
		else:
			cur = t
	if cur != "":
		out.append(cur)
	return out.slice(0, 3)


func _legend_swatch(kind: String, c: Vector2, col: Color) -> void:
	match kind:
		"fog":
			ci.draw_circle(c, 5, col)
			ci.draw_arc(c, 5, 0, TAU, 14, Color(Gfx.TEXT_DIM, col.a), 1.0, true)
		"you":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(5, 4), c + Vector2(-5, 4)]), col)
		"echo":
			for i in 3:
				ci.draw_line(c + Vector2(-6 + i * 4.5, 0), c + Vector2(-4 + i * 4.5, 0), col, 2.0)
		"guard":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(5, -5), c + Vector2(5, 5)]), Color(col, col.a * 0.6))
		"cam":
			ci.draw_rect(Rect2(c - Vector2(5, 3), Vector2(8, 6)), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(3, 0), c + Vector2(6, -3), c + Vector2(6, 3)]), col)
		"exit":
			ci.draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), Color(0, 0, 0, 0), false, 1.6)
			ci.draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), col, false, 1.6)
			ci.draw_line(c + Vector2(-2, 0), c + Vector2(3, 0), col, 1.6)
		_:
			ci.draw_circle(c, 4, col)
			ci.draw_arc(c, 6.5, 0, TAU, 16, Color(col, col.a * 0.6), 1.2, true)


## Hold-Tab planning tablet: the crew's scouted map (fog of war kept across loops),
## everyone's markers, pings and echo paths, and where the job stands. You walk at half
## speed while it's up. Render only: the sim just sees the TABLET input bit.
func _draw_tablet(t: float, shut := 1.0) -> void:
	if game.minimap_vp == null:
		_modal_t0("tablet", false)
		return
	# open: it rises 14 px and grows from 97 %, quick (Ui.FAST); shut (0..1): the way back, faster
	var since := Gfx.now() - _modal_t0("tablet", true) if shut >= 1.0 else 1.0
	var ta := Ui.ease_out(since / Ui.FAST) * shut
	var tex: Texture2D = game.minimap_vp.get_texture()
	var ts := Vector2(game.minimap_vp.size)
	# the 16:9 area, allowed up to 1.3x wider on ultrawide if the map is wide enough
	var aw := minf(W - 140, (H - 130) * 16.0 / 9.0 * 1.3)
	var area := Rect2(W / 2.0 - aw / 2.0, 70, aw, H - 130)
	# legend: each swatch is the shape it stands for on the map. It wraps into as many rows as
	# its width needs (a narrow phone, a short tablet): the frame grows for them and the map
	# gives up the height, so no row falls off the frame or the screen
	var me: Actor = game.local_view().actor
	var you_c: Color = me.color if me != null else Gfx.TEXT
	var items := [["fog", Color(0.04, 0.045, 0.06), "Unscouted"], ["you", you_c, "You"], ["echo", Gfx.GHOST_TINT, "Echo paths"],
		["guard", Gfx.DANGER, "Guard view"], ["cam", Gfx.DANGER, "Camera"], ["exit", Gfx.GOOD, "Exit"],
		["ping", Gfx.GOLD, "Ping (%s, hold: wheel)" % GameSettings.inst().hint("p1_ping")]]
	if game.level != null and game.level.has_cat:
		items.insert(4, ["guard", Level.CAT_VIEW, "Cat view (sees moves)"])
	var touch_keys := Ui.compact and Touch.on      # (the TABLET button puts it away: no key hint)
	var key_w := 0.0 if touch_keys else Ui.key_hint_w(GameSettings.inst().hint("p1_tablet"), "Put away", 12)
	var btns: Array = game.touch_ui._buttons() if touch_keys and game.touch_ui != null else []
	var mr := Rect2()
	var frame := Rect2()
	var legend: Array = []
	var extra := 0.0
	for _pass in 2:
		var k := minf(area.size.x / ts.x, (area.size.y - 60 - extra) / ts.y)
		mr = Rect2(area.get_center() - ts * k / 2.0 + Vector2(0, 14 - extra / 2.0 + (1.0 - ta) * 14.0), ts * k)
		frame = mr.grow(18)
		frame.position.y -= 34
		frame.size.y += 34 + 22 + extra
		frame.size.x = clampf(maxf(frame.size.x, 720.0), 0.0, W - 16.0)     # room for the header and the legend, on screen
		frame.position.x = clampf(mr.get_center().x - frame.size.x / 2.0, 8.0, W - 8.0 - frame.size.x)
		legend = _tablet_legend(items, frame, frame.end.y - 14 - extra, key_w, btns)
		var want: float = float(legend[legend.size() - 1][1]) - (frame.end.y - 14 - extra) if not legend.is_empty() else 0.0
		if want <= extra:
			break
		extra = want
	ci.draw_rect(Rect2(-W, -H, W * 3, H * 3), Color(0.0, 0.0, 0.02, 0.55 * ta))
	var pop := Ui.scale_at(ci, frame.get_center(), lerpf(0.97, 1.0, ta) if not Ui.calm_motion else 1.0)
	# the device: a dark bezel with a soft shadow, the screen inset
	Ui.shadow(ci, frame.grow(8), 20, 30.0, 0.6 * ta, Vector2(0, 12))
	Ui.grad_rrect(ci, frame.grow(8), Color(0.13, 0.14, 0.17, ta), Color(0.07, 0.075, 0.09, ta), 20)
	ci.draw_style_box(Ui.box(Color(0, 0, 0, 0), 20, Color(1, 1, 1, 0.1 * ta), 1.0), frame.grow(8))
	Ui.rrect(ci, frame, Color(0.015, 0.02, 0.03, ta), 12, Color(0, 0, 0, 0.6 * ta), 1)
	Ui.blueprint(ci, Rect2(frame.position + Vector2(6, 40), frame.size - Vector2(12, 64)), 0.03 * ta)
	ci.draw_texture_rect(tex, mr, false, Color(1, 1, 1, ta))
	var hy := frame.position.y + 26
	Ui.eyebrow(ci, Vector2(frame.position.x + 18, hy), "TABLET", Color(Gfx.GOLD, ta))
	# hierarchy: TABLET, then where the loop stands (bold), then what the map is (dim)
	var sx := frame.position.x + 28 + Ui.eyebrow_w("TABLET")
	var left_s := "Loop %d  ·  %s left" % [game.loop_no, game.fmt_time(maxi(game.loop_ticks - game.tick, 0))]
	ci.draw_string(Gfx.bold(), Vector2(sx, hy), left_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT, 0.95 * ta))
	var objs: Dictionary = game.objective(game.local_view())
	var next_w := Ui.badge_w("NEXT: %s" % String(objs["label"]).to_upper(), 11) if not objs.is_empty() else 0.0
	var dim_s := "·  Scouted map, kept between loops"
	var dx := sx + Gfx.text_w(Gfx.bold(), left_s, 12) + 10
	var badge_r := _clear_of(btns, frame.end.x - 16, hy - 14, hy + 6)     # (a phone: left of the corner buttons over the header)
	if dx + Gfx.text_w(Gfx.font(), dim_s, 12) < badge_r - 16 - next_w:     # (never under the NEXT badge)
		ci.draw_string(Gfx.font(), Vector2(dx, hy), dim_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM.lightened(0.15), 0.95 * ta))
	if not objs.is_empty():
		var s := "NEXT: %s" % String(objs["label"]).to_upper()
		var bw := next_w
		Ui.badge(ci, Vector2(badge_r - bw / 2.0, hy - 4), s, objs["col"], 11, 8.0, ta)
	if objs.has("p2"):     # only once the crew has seen it (never a ring in unscouted black)
		var op: Vector2 = mr.position + Vector2(objs["p2"]) * (mr.size.x / (game.level.w * Level.TILE))
		var pulse := 0.5 + 0.5 * sin(t * 5.0)
		ci.draw_arc(op, 9 + pulse * 5, 0, TAU, 28, Color(objs["col"], 0.9 - pulse * 0.5), 2.0, true)
	# viewing cones for the crew (same colours / shapes as their markers)
	var kk: float = mr.size.x / (game.level.w * Level.TILE)
	for v in game.views:
		if v.actor == null:
			continue
		var p: Vector2 = mr.position + v.actor.position * kk
		var a: float = v.yaw
		var pts := PackedVector2Array([p, p + Vector2.from_angle(a - 0.45) * 26, p + Vector2.from_angle(a + 0.45) * 26])
		ci.draw_colored_polygon(pts, Color(v.actor.color, 0.3))
	for l in legend:
		var e: Array = l[2]
		_legend_swatch(String(e[0]), Vector2(l[0] + 5, l[1] - 4), Color(e[1], ta))
		ci.draw_string(Gfx.font(), Vector2(l[0] + 16, l[1]), e[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT, 0.85 * ta))
	if game.fog != null and game.fog.intel != 0:     # bought intel (progression): what this tablet adds
		var names: Array = []
		for pair in [[Fog.I_BLUEPRINT, "Layout"], [Fog.I_GUARDS, "Guard routes"], [Fog.I_CAMS, "Cameras"], [Fog.I_TIP, "Tip"]]:
			if game.fog.intel & pair[0]:
				names.append(pair[1])
		var s := "INTEL  ·  " + "  ·  ".join(names).to_upper()
		var pw := Ui.badge_w(s, 11)
		Ui.badge(ci, Vector2(frame.position.x + 18 + pw / 2.0, frame.position.y + 46), s, Gfx.GOLD, 11, 8.0, ta)
	if not touch_keys:
		Ui.key_hint(ci, Vector2(frame.end.x - 16 - key_w, frame.end.y - 14), GameSettings.inst().hint("p1_tablet"), "Put away", 12, 0.95 * ta)
	Ui.unscale(ci, pop)


## The tablet legend's places: [x, baseline y, item] per entry, in rows from `y0` down, each row
## inside the frame, left of the key hint (`key_w`), and clear of any touch
## button `btns` ([id, centre, radius, ...]) that sits over that row.
func _tablet_legend(items: Array, frame: Rect2, y0: float, key_w: float, btns: Array) -> Array:
	var out: Array = []
	var y := y0
	var x0 := frame.position.x + 18
	var right := _clear_of(btns, frame.end.x - 24 - key_w, y - 12, y + 4)
	var x := x0
	for e in items:
		var iw := 16.0 + Gfx.text_w(Gfx.font(), e[2], 12) + 22.0
		if x + iw > right and x > x0:
			x = x0
			y += 20
			right = _clear_of(btns, frame.end.x - 24 - key_w, y - 12, y + 4)
		out.append([x, y, e])
		x += iw
	return out


## The right edge `right`, moved left of every touch button that crosses the band y0..y1
## (only buttons in the right half of the screen; none on a desktop).
func _clear_of(btns: Array, right: float, y0: float, y1: float) -> float:
	for b in btns:
		var c: Vector2 = b[1]
		var r := float(b[2])
		if c.x > W / 2.0 and c.y + r > y0 and c.y - r < y1:
			right = minf(right, c.x - r - 10.0)
	return right


## A slim compass across the top of the view: headings, plus a diamond toward the objective.
const COMPASS_HALF := 150.0


## One band under the top bar shared by the compass and the objective (and kept clear of the
## online "Waiting for…" pill, which sits under the right plate).
## A phone's touch layout: where the HUD's text goes so no button covers it
## (TouchLayout.hud_zones), else {}.
func touch_zones() -> Dictionary:
	if not (Ui.compact and Touch.on):
		return {}
	return TouchLayout.hud_zones(Vector2(W, H), TouchLayout.opts_from(GameSettings.inst()), Touch.insets())


func _top_stack_y() -> float:
	if game.level != null and game.level.rush:
		return 90.0      # (under the money bar and the pockets)
	return 106.0 if ModesHud._active(game) else 78.0


func _draw_compass(v: PlayerView) -> void:
	if game.get("tablet_up") == true:
		return
	# only while you move or turn: it fades in at once and out ~1.5 s after you stop (to 0.35)
	var now := Gfx.now()
	var st: Dictionary = _compass.get(v, {"yaw": v.yaw, "pos": Vector2.ZERO, "at": -10.0})
	var pos: Vector2 = v.actor.position if v.actor != null else Vector2.ZERO
	if absf(wrapf(v.yaw - float(st["yaw"]), -PI, PI)) > 0.002 or pos.distance_squared_to(st["pos"]) > 0.0001:
		st["at"] = now
	st["yaw"] = v.yaw
	st["pos"] = pos
	_compass[v] = st
	var ka := Ui.glide(["compass", v.get_instance_id()], 1.0 if now - float(st["at"]) < 1.5 else 0.35, 6.0)
	var r: Rect2 = v.rect
	var cx := r.get_center().x
	var y := r.position.y + _top_stack_y()
	var half := COMPASS_HALF
	var span := PI * 0.75          # what the strip shows either side of straight ahead
	var cr := Rect2(cx - half - 8, y - 11, half * 2 + 16, 22)
	if game.design_hud != null and game.design_hud.under_tip(cr):
		return
	Ui.rrect(ci, cr, Color(Ui.INK_1, 0.55 * ka), 11)
	Ui.hfade(ci, Rect2(cr.get_center().x, cr.position.y, cr.size.x / 2.0, cr.size.y), Color(0, 0, 0, 0.3 * ka))
	Ui.hfade(ci, Rect2(cr.position.x, cr.position.y, cr.size.x / 2.0, cr.size.y), Color(0, 0, 0, 0.3 * ka), true)
	# 2D map: x east, y south; yaw 0 = east
	for d in [[-PI / 2, "N"], [0.0, "E"], [PI / 2, "S"], [PI, "W"], [-PI / 4, "NE"], [PI / 4, "SE"], [3 * PI / 4, "SW"], [-3 * PI / 4, "NW"]]:
		var rel := wrapf(float(d[0]) - v.yaw, -PI, PI)
		if absf(rel) > span:
			continue
		var x := cx + rel / span * half
		var a := (0.45 + 0.55 * (1.0 - absf(rel) / span)) * ka
		var main: bool = String(d[1]).length() == 1
		Gfx.text_c(ci, Gfx.heading() if main else Gfx.font(), Vector2(x, y + 4), d[1], 12 if main else 11,
			Color(Color.WHITE, a * (0.95 if main else 0.75)))
	for i in 24:
		var rel := wrapf(i * TAU / 24.0 - v.yaw, -PI, PI)
		if absf(rel) > span or i % 3 == 0:
			continue
		var x := cx + rel / span * half
		ci.draw_line(Vector2(x, y - 7), Vector2(x, y - 3), Color(1, 1, 1, 0.3 * ka * (1.0 - absf(rel) / span)), 1.0)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(cx - 4, y - 12), Vector2(cx + 4, y - 12), Vector2(cx, y - 7)]), Color(1, 1, 1, 0.9 * ka))
	var obj: Dictionary = game.objective(v)
	if obj.has("p2") and v.actor != null:
		var goal_c := Level.cell_of(obj["p2"])
		var wc: Vector2i = VaultEntry.route_memo(game.level, game.fog, v.actor.cell(), goal_c)[0]
		var to: Vector2 = (Vector2(obj["p2"]) if wc == goal_c else Level.center(wc)) - v.actor.position      # (as the marker)
		var rel := wrapf(to.angle() - v.yaw, -PI, PI)
		var x := cx + clampf(rel / span, -1.0, 1.0) * half
		var col: Color = Color(obj["col"], obj["col"].a * maxf(ka, 0.6))
		var p := Vector2(x, y + 15)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), col)


const UNDER_STAMINA := 60.0     # the stamina bar's strip (design_hud.gd, 44-52 px under the crosshair) stays free
var _prompt_kind := ""
var _prompt_at := 0.0         # when this prompt came up
var _prompt_seen := {}          # icon kind -> times shown this session (verbs spelled out at first)


## The use prompt: only when you're close to something and looking at it. Neutral by
## default ("E" and a small icon); the Guided labels setting spells the action out.
func _draw_prompt(v: PlayerView, c: Vector2) -> void:
	var a: Actor = v.actor
	if game.state_name() != "PLAYING" or a == null or game.get("tablet_up") == true or game.get("keypad_open") == true \
			or (game.get("ping_wheel") == true or game.get("emote_wheel") == true) or game.lockpick != null or a.down > 0 or a.grab_t > 0:
		return
	var info: Dictionary = game.level.interact_info(a) if a.bin < 0 else {}      # (RushUi says it, under the lid)
	if info.is_empty():
		_prompt_kind = ""
		_draw_vault_card(v, c)
		return
	if info.get("icon", "") == "drop" and fx.since("pickup") < 0.7:
		return            # (the "+$400" chip takes off from right here)
	if info.has("cell") and game.fog != null and game.fog.hidden(info["cell"]):
		return            # a hidden latch / passage you haven't found: no prompt gives it away
	var on: Vector2 = VaultEntry.face(game.level, info["cell"], a.position) if info.has("cell") else Vector2(info["pos"])
	var to: Vector2 = on - a.position
	if to.length() > 14.0 and absf(wrapf(to.angle() - v.yaw, -PI, PI)) > deg_to_rad(55.0):
		return
	var kind := String(info.get("icon", "hand"))
	if kind != _prompt_kind:      # a new prompt: count it (the verb is spelled out the first 3 times)
		_prompt_kind = kind
		_prompt_at = Gfx.now()
		_prompt_seen[kind] = int(_prompt_seen.get(kind, 0)) + 1
	if kind == "drop" and a.held != null and game.level.rush and Gfx.now() - _prompt_at > 3.5:
		return            # (said once: it sat on your hands and the gold; the card at the bottom left stays)
	var guided: bool = kind != "drop" or game.get("guided_labels") == true or int(_prompt_seen.get(kind, 0)) <= 3     # (a bare icon told newcomers nothing)
	var hold: bool = info.get("hold", false)
	# under what it's about (its screen point), kept near the crosshair
	var sp: Vector3 = v.to_screen(Heist3D.p3(on, 0.4)) if v.cam != null else Vector3(c.x, c.y, -1)
	var anchor := c + Vector2(0, 30)
	if sp.z > 0.0:
		anchor = c + (Vector2(sp.x, sp.y) + Vector2(0, 24) - c).limit_length(140.0)
	anchor.y = maxf(anchor.y, c.y + UNDER_STAMINA)
	# a device that needs more hands at once and isn't moving: "1 / 2" and a crew glyph
	var need: Vector2i = game.level.coop_need(a, game.ghosts + game.lives)
	if need != Vector2i.ZERO and kind != "relay":      # (switches in order aren't a matter of hands: the goal line counts them)
		var txt := "%d / %d" % [need.x, need.y]
		var nw := Gfx.text_w(Gfx.bold(), txt, 13) + 40
		var nr := Rect2(anchor.x - nw / 2.0, anchor.y + 40, nw, 24)
		var pulse := 0.6 + 0.4 * absf(sin(Gfx.now() * 4.0))
		Ui.rrect(ci, nr, Color(Ui.INK_1, 0.75), 12, Color(Gfx.GOLD, 0.5 * pulse), 1)
		var col := Color(Gfx.GOLD, pulse)
		ci.draw_circle(nr.position + Vector2(13, 9), 3.2, col)          # a little person: head
		ci.draw_arc(nr.position + Vector2(13, 19), 6.0, PI, TAU, 10, col, 2.0)   # shoulders
		Gfx.text_c(ci, Gfx.bold(), nr.position + Vector2(nw / 2.0 + 10, 12), txt, 13, col)
	var key := GameSettings.inst().hint("p1_use")
	var kw := Ui.keycap_w(key, 13)
	var hold_w := Gfx.text_w(Gfx.font(), "Hold", 13) + 8.0 if hold else 0.0
	var prompt: String = Ui.cap(String(info["verb"])) if guided else ""
	var lw := Gfx.text_w(Gfx.font(), prompt, 14) + 10.0 if guided else 22.0
	var pr := Rect2(0, anchor.y, 9 + kw + 8 + hold_w + lw + 12, 30)
	pr.position.x = anchor.x - pr.size.x / 2.0
	Ui.shadow(ci, pr, 15, 10.0, 0.35, Vector2(0, 3))
	Ui.rrect(ci, pr, Color(Ui.INK_1, 0.82), 15, Color(1, 1, 1, 0.12), 1.25)
	var x := pr.position.x + 9
	Ui.keycap_c(ci, x, pr.get_center().y, key, 13)
	x += kw + 8
	if hold:
		ci.draw_string(Gfx.font(), Vector2(x, Ui.hint_baseline(pr.get_center().y, 13)), "Hold", HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Gfx.TEXT_DIM.lightened(0.2))
		x += hold_w
	if guided:
		ci.draw_string(Gfx.font(), Vector2(x, Ui.hint_baseline(pr.get_center().y, 14) + 0.5), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Gfx.TEXT)
	else:
		_icon(kind, Vector2(pr.end.x - 18, pr.get_center().y), Gfx.TEXT)
	_draw_hold_progress(a, pr)
	if kind == "mirror":      # is the beam getting through?
		var note: Array = VaultEntry.beam_note(game.level, a)
		if not note.is_empty():
			Gfx.pill(ci, Vector2(pr.get_center().x, pr.end.y + 22.0), note[0], 13, Color(Ui.INK_1, 0.86),
				Gfx.GOOD if note[1] else Gfx.GOLD, 10)


## At the shut vault door with nothing to press: a card that says it is the vault, that the door
## itself can't be used, and what opens it. (Players pushed at it and looked for a prompt.)
func _draw_vault_card(v: PlayerView, c: Vector2) -> void:
	var st: Dictionary = VaultEntry.door_ahead(game.level, game.fog, v.actor, v.yaw)
	if st.is_empty():
		_draw_sensor_card(v, c)
		return
	var head := "Vault locked" if st["vault"] else "Door locked"
	if int(st["need"]) > 1:
		head += "  ·  %d of %d" % [st["on"], st["need"]]
	var line := String(st["rule"])
	if RushHeist.on(game.level):
		var dc := RushHeist.door_card(game.level, v.actor, st["vault"])
		if dc.is_empty():
			return
		head = dc[0]
		line = dc[1]
	elif game.level.rush and String(st["next"]["kind"]) == "switch":
		if v.actor.cop or Rush.charging(v.actor) and v.actor.power == "bruiser":
			return      # (no business of a guard's, and a Bruiser on the way through needs no card)
		head = "Cracked door"
		line = {"bruiser": "Sprint through it", "bomber": "Drop a bomb next to it"}.get(v.actor.power, "Only a Bruiser or a bomb breaks it")
	if not game.level.rush and String(st["next"]["kind"]) == "key" and not (st["next"]["left"] as Array).any(func(kc): return VaultEntry.known(game.fog, kc)):
		var wind := VaultEntry.bearing(game.level, game.fog, v.actor.position, st["next"]["left"])
		if wind != "" and not st["next"].get("guard", false):
			line += ": look " + wind
	var help := VaultEntry.help(game.level, game.recordings, st)
	if not help.is_empty():
		line = help["line"]
	elif int(st["left_s"]) > 0:
		line = "%s: %d s left" % [st["next"]["name"], st["left_s"]]
	var tip := ""
	var nk := String(st["next"]["kind"])
	if not help.is_empty():
		pass
	elif nk == "plate" and game.level.rush:
		tip = "Step on it: the door stays open for %d seconds." % (int(game.level.def["hold"]) / 60)
	elif nk == "plate":
		if game.lives.size() == 1:
			tip = "Alone? Stand on it, press %s to end the loop, and your echo holds it next time." % GameSettings.inst().hint("p1_done")
	elif nk in ["shuttle", "button"] and game.lives.size() == 1:
		tip = "Alone? Press them for a while, then %s: your echo opens it while you wait here." % GameSettings.inst().hint("p1_done")
	elif (int(st["need"]) > 1 and nk in ["wheel", "dualkey", "cryptex", "relay"]) and game.lives.size() == 1:
		tip = "Alone? Your echoes from earlier loops count too."
	var w := maxf(maxf(Gfx.text_w(Gfx.bold(), head, 15) + 24.0, Gfx.text_w(Gfx.font(), line, 14)), Gfx.text_w(Gfx.font(), tip, 12)) + 36.0
	var r := Rect2(c.x - w / 2.0, c.y + 60.0, w,      # (under the stamina bar)
		 54.0 if tip == "" else 73.0)
	Ui.shadow(ci, r, 14, 10.0, 0.35, Vector2(0, 3))
	Ui.rrect(ci, r, Color(Ui.INK_1, 0.86), 14, Color(Gfx.GOLD, 0.45), 1.25)
	var hx := c.x - (Gfx.text_w(Gfx.bold(), head, 15) + 20.0) / 2.0
	var lp := Vector2(hx + 5.0, r.position.y + 19.0)          # a little padlock
	ci.draw_arc(lp + Vector2(0, -3), 3.6, PI, TAU, 10, Gfx.GOLD, 1.6)
	Gfx.rrect(ci, Rect2(lp + Vector2(-5.5, -3), Vector2(11, 8.5)), Gfx.GOLD, 2)
	ci.draw_string(Gfx.bold(), Vector2(hx + 20.0, r.position.y + 24.0), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.GOLD)
	Gfx.text_c(ci, Gfx.font(), Vector2(c.x, r.position.y + 39.0), line, 14, Gfx.TEXT)
	if tip != "":
		Gfx.text_c(ci, Gfx.font(), Vector2(c.x, r.position.y + 58.0), tip, 12, Gfx.TEXT_DIM.lightened(0.25))


## Looking at a light sensor or a mirror that doesn't turn: they look like switches, so a small
## line says what they are.
func _draw_sensor_card(v: PlayerView, c: Vector2) -> void:
	if game.level.dev == null:
		return
	var here: Vector2i = v.actor.cell()
	for p in game.level.plates:      # standing on a plate: what it is doing
		if p["cell"] == here:
			var what := VaultEntry.controls(game.level, p["ch"])
			if what != "":
				Gfx.pill(ci, c + Vector2(0, 76), ("This plate works %s while someone stands on it" % what) if not game.level.rush else "This plate opens %s for %d s" % [what, int(game.level.def.get("hold", Rush.DOOR)) / 60], 13, Color(Ui.INK_1, 0.86), Gfx.TEXT, 10)
			return
	# at the edge of a drop, facing it
	var ahead := Level.cell_of(v.actor.position + Vector2.from_angle(v.yaw) * Level.TILE * 1.1)
	if game.level.tile_at(ahead) == Level.CHASM:
		Gfx.pill(ci, c + Vector2(0, 76), "A deep gap: too wide to jump, but you can throw things across", 13, Color(Ui.INK_1, 0.86), Gfx.TEXT, 10)
		return
	for row in [[game.level.dev.receivers, "Light sensor: aim the beam here with a mirror"], [game.level.dev.mirrors, "This mirror is fixed: it only passes the beam on"]]:
		for d in row[0]:
			if d.has("fixed") and not d["fixed"]:
				continue
			var to: Vector2 = Level.center(d["cell"]) - v.actor.position
			if to.length() < 1.9 * Level.TILE and absf(wrapf(to.angle() - v.yaw, -PI, PI)) < deg_to_rad(30.0):
				Gfx.pill(ci, c + Vector2(0, 76), row[1], 13, Color(Ui.INK_1, 0.86), Gfx.TEXT, 10)
				return


## A device that takes a steady hold (tape hack, card lift): a filling bar under the prompt.
func _draw_hold_progress(a: Actor, pr: Rect2) -> void:
	if game.level.dev == null and not game.level.rush:
		return
	var k: float = game.level.dev.hold_progress(a) if game.level.dev != null else -1.0
	if game.level.rush and a.drill_t > 0:
		k = float(a.drill_t) / Rush.CRACK
	if k < 0.0:
		return
	var bar := Rect2(pr.position.x + 14, pr.end.y + 5, pr.size.x - 28, 3)     # one 3-unit hold bar (as the gadget meters)
	Ui.meter(ci, bar, k, Gfx.GOOD, Color(0, 0, 0, 0.5), true)


## Little line icons for the prompt (no words).
func _icon(kind: String, p: Vector2, col: Color) -> void:
	match kind:
		"key":
			ci.draw_arc(p + Vector2(-4, 0), 4, 0, TAU, 14, col, 1.6)
			ci.draw_line(p + Vector2(0, 0), p + Vector2(8, 0), col, 1.6)
			ci.draw_line(p + Vector2(6, 0), p + Vector2(6, 3), col, 1.6)
		"keypad":
			for i in 9:
				ci.draw_circle(p + Vector2(-5 + (i % 3) * 5, -5 + (i / 3) * 5), 1.3, col)
		"hold":
			ci.draw_arc(p, 6, -PI / 2, PI, 18, col, 1.6)
			ci.draw_circle(p, 2.0, col)
		"talk":   # two speech bubbles
			Gfx.rrect(ci, Rect2(p + Vector2(-8, -7), Vector2(11, 8)), col, 3)
			Gfx.rrect(ci, Rect2(p + Vector2(-1, -1), Vector2(10, 8)), Color(col, 0.6), 3)
		"boost":   # a crouched egg with a hand-up arrow over it
			ci.draw_arc(p + Vector2(-2, 4), 4.5, PI, TAU, 10, col, 1.6)
			ci.draw_line(p + Vector2(-6.5, 4), p + Vector2(2.5, 4), col, 1.6)
			ci.draw_line(p + Vector2(5, 5), p + Vector2(5, -6), col, 1.6)
			ci.draw_polyline(PackedVector2Array([p + Vector2(2, -3), p + Vector2(5, -6), p + Vector2(8, -3)]), col, 1.6)
		"climb":
			ci.draw_polyline(PackedVector2Array([p + Vector2(-6, 3), p + Vector2(0, -4), p + Vector2(6, 3)]), col, 1.8)
			ci.draw_line(p + Vector2(0, -4), p + Vector2(0, 7), col, 1.6)
		"give":
			ci.draw_line(p + Vector2(-7, 0), p + Vector2(6, 0), col, 1.6)
			ci.draw_polyline(PackedVector2Array([p + Vector2(2, -4), p + Vector2(7, 0), p + Vector2(2, 4)]), col, 1.6)
		"drop":
			ci.draw_line(p + Vector2(0, -7), p + Vector2(0, 5), col, 1.6)
			ci.draw_polyline(PackedVector2Array([p + Vector2(-4, 1), p + Vector2(0, 6), p + Vector2(4, 1)]), col, 1.6)
		"card":   # a keycard with a chip
			Gfx.rrect(ci, Rect2(p + Vector2(-8, -5), Vector2(16, 10)), Color(0, 0, 0, 0), 2, col, 1.4)
			ci.draw_rect(Rect2(p + Vector2(-5, -2), Vector2(4, 3)), col)
			ci.draw_line(p + Vector2(1, 2), p + Vector2(6, 2), col, 1.2)
		"palm":   # an open hand
			ci.draw_arc(p + Vector2(0, 3), 4.5, 0, TAU, 14, col, 1.6)
			for i in 4:
				ci.draw_line(p + Vector2(-4.5 + i * 3, 0), p + Vector2(-5.5 + i * 3.6, -7 + absf(i - 1.5) * 1.2), col, 1.5)
			ci.draw_line(p + Vector2(4, 3), p + Vector2(8, 0), col, 1.5)
		"relay":  # two buttons joined by an arrow
			ci.draw_circle(p + Vector2(-5, 0), 2.6, col)
			ci.draw_arc(p + Vector2(5, 0), 2.6, 0, TAU, 12, col, 1.4)
			ci.draw_line(p + Vector2(-2, 0), p + Vector2(2, 0), col, 1.2)
		"fuse":   # a toggle switch
			Gfx.rrect(ci, Rect2(p + Vector2(-4, -7), Vector2(8, 14)), Color(0, 0, 0, 0), 2, col, 1.4)
			ci.draw_line(p + Vector2(0, 1), p + Vector2(3, -5), col, 2.0)
		"radio":  # a boombox
			Gfx.rrect(ci, Rect2(p + Vector2(-8, -4), Vector2(16, 10)), Color(0, 0, 0, 0), 2, col, 1.4)
			ci.draw_arc(p + Vector2(-4, 1), 2.2, 0, TAU, 10, col, 1.2)
			ci.draw_arc(p + Vector2(4, 1), 2.2, 0, TAU, 10, col, 1.2)
			ci.draw_line(p + Vector2(-5, -4), p + Vector2(-2, -8), col, 1.2)
		"mirror": # a slanted pane with a bent ray
			ci.draw_line(p + Vector2(-6, 6), p + Vector2(6, -6), col, 2.2)
			ci.draw_polyline(PackedVector2Array([p + Vector2(-8, 0), p + Vector2(0, 0), p + Vector2(0, -8)]), Color(col, 0.6), 1.2)
		"ring":   # a dial ring with a notch mark
			ci.draw_arc(p, 6.5, 0, TAU, 18, col, 1.6)
			ci.draw_arc(p, 3.0, 0, TAU, 10, Color(col, 0.6), 1.2)
			ci.draw_line(p + Vector2(0, -9), p + Vector2(0, -5), col, 2.0)
		"tape":   # two reels
			ci.draw_arc(p + Vector2(-4, 0), 3.4, 0, TAU, 12, col, 1.5)
			ci.draw_arc(p + Vector2(4, 0), 3.4, 0, TAU, 12, col, 1.5)
			ci.draw_line(p + Vector2(-4, 3.4), p + Vector2(4, 3.4), col, 1.2)
		"gear", "safe":
			ci.draw_arc(p, 5, 0, TAU, 16, col, 1.6)
			for i in 6:
				ci.draw_line(p + Vector2.from_angle(i * TAU / 6) * 5, p + Vector2.from_angle(i * TAU / 6) * 7.5, col, 1.6)
		_:
			ci.draw_circle(p, 3.0, col)
			ci.draw_arc(p, 6.5, 0, TAU, 16, Color(col, 0.6), 1.2)


## Ping wheel (hold Q / Y): three wedges round the screen centre, picked with the mouse or
## the right stick; letting go sends the highlighted kind, the centre cancels.
func _draw_ping_wheel(_t: float, shut := 1.0) -> void:
	# [kind, angle of the wedge centre, colour, word, glyph]: distinct lightness per wedge and a
	# real glyph each, so it never rests on hue alone
	_draw_wheel([[Actor.PING_GO, -PI / 2, Gfx.GOOD.lightened(0.05), "Go here", "ping_go"],
			[Actor.PING_DANGER, -PI / 6 + PI / 3, Gfx.DANGER.darkened(0.25), "Danger", "ping_danger"],
			[Actor.PING_WAIT, PI + PI / 6 - PI / 3, Gfx.GOLD.lightened(0.25), "Wait", "ping_wait"]],
		2 * PI / 3, _wheel_pick, _wheel_open_at, shut, "ping", 1.0, "Let go to ping  ·  Centre cancels")


## Emote wheel (hold T / D-pad left): eight fun emotes (Cute.WHEEL, clockwise from the top)
## in the ping wheel's look, a bit bigger so eight labels fit; each wedge in the crew colour.
func _draw_emote_wheel(_t: float, shut := 1.0) -> void:
	var v: PlayerView = game.local_view()
	var col: Color = Gfx.PLAYER.get(v.player if v != null else "A", Gfx.GOLD)
	var ws: Array = []
	for i in Cute.WHEEL.size():
		ws.append([i, -PI / 2 + i * TAU / Cute.WHEEL.size(), col.lightened(0.12 if i % 2 == 0 else -0.05).darkened(0.1),
			Cute.WHEEL[i][1], "emote:" + String(Cute.WHEEL[i][0])])
	_draw_wheel(ws, TAU / Cute.WHEEL.size(), _emote_pick, _emote_open_at, shut, "emote", 1.3, "Let go to emote  ·  Centre cancels")


## The wheel both share: wedges [kind, centre angle, colour, word, glyph] of `span` radians,
## `big` scales the radii. Open: a quick pop from 82 % with a little overshoot; shut: it
## shrinks back (the picked wedge stays lit as it goes). Reduce motion: a plain fade.
func _draw_wheel(wedges: Array, span_full: float, pick: int, open_at: float, shut: float, key: String, big: float,
		hint: String) -> void:
	var c := Vector2(W / 2, H / 2)
	var since := Gfx.now() - open_at
	var a := clampf(since / 0.1, 0.0, 1.0) * shut
	var sc := 1.0
	if not Ui.calm_motion:
		sc = lerpf(0.82, 1.0, Ui.ease_out_back(since / 0.16, 2.2)) if shut >= 1.0 else lerpf(0.9, 1.0, shut)
	var pop := Ui.scale_at(ci, c, sc)
	ci.draw_circle(c, 120 * big, Color(Ui.INK_0, 0.62 * a))
	ci.draw_arc(c, 120 * big, 0, TAU, 48, Color(1, 1, 1, 0.08 * a), 1.0, not Ui.lite)
	var gap := 0.05 if span_full > 1.0 else 0.035
	for w in wedges:
		var on: bool = pick == w[0]
		var col: Color = w[2]
		# hover: the wedge slides out along its angle and pops (Ui.sel_bump), then rests 6 px out
		var hb := Ui.sel_bump([key, w[0]], on and shut >= 1.0, 0.24)
		var push := Vector2.from_angle(w[1]) * ((6.0 if on else 0.0) + 5.0 * hb)
		var o := c + push
		var a0: float = w[1] - span_full / 2 + gap
		var span := span_full - 2 * gap
		var r_out := 108.0 * big + (4.0 if on else 0.0)
		var pts := PackedVector2Array()
		for i in 13:
			pts.append(o + Vector2.from_angle(a0 + span * i / 12.0) * r_out)
		for i in 13:
			pts.append(o + Vector2.from_angle(a0 + span * (12 - i) / 12.0) * 32.0 * big)
		ci.draw_colored_polygon(pts, Color(col, (0.82 if on else 0.24) * a))
		pts.append(pts[0])
		ci.draw_polyline(pts, Color(1, 1, 1, (0.9 if on else 0.12) * a), 2.0 if on else 1.0, not Ui.lite)
		var lp: Vector2 = o + Vector2.from_angle(w[1]) * 70 * big
		var gc := lp + Vector2(0, -9)
		var gs := 1.0 + 0.18 * hb
		ci.draw_circle(gc, 15.0 * gs, Color(Ui.INK_0, 0.35 * a) if on else Color(0.1, 0.1, 0.12, 0.85 * a))
		var gcol := Color(1, 1, 1, a) if on else Color(col.lightened(0.35), 0.95 * a)
		var gid := String(w[4])
		if gid.begins_with("emote:"):
			_emote_glyph(gid.substr(6), gc, 17.0 * gs, gcol, since if on else 0.0)
		else:
			Ui.glyph(ci, gid, gc, 17.0 * gs, gcol)
		Gfx.text_c(ci, Gfx.bold(), lp + Vector2(0, 19), w[3], 12 if big <= 1.0 else 11,
			Color(1, 1, 1, a) if on else Color(Gfx.TEXT, 0.8 * a))
	# the hub names the choice (or that letting go here cancels)
	ci.draw_circle(c, 25, Color(Ui.INK_2, 0.8 * a))
	ci.draw_arc(c, 25, 0, TAU, 32, Color(1, 1, 1, 0.22 * a), 1.0, not Ui.lite)
	if pick < 0:
		Gfx.text_c(ci, Gfx.font(), c + Vector2(0, 0.5), "Cancel", Ui.tmin(), Color(Gfx.TEXT_DIM, a))
	if game.ping_aim.length() > 30.0 and shut >= 1.0:
		var tip: Vector2 = c + game.ping_aim.limit_length(100)
		ci.draw_line(c + game.ping_aim.normalized() * 25.0, tip, Color(1, 1, 1, 0.8 * a), 2.0)
		ci.draw_circle(tip, 3.0, Color(1, 1, 1, 0.8 * a))
	Ui.unscale(ci, pop)
	if shut >= 1.0:
		Gfx.pill(ci, c + Vector2(0, 120 * big + 32), hint, 12, Color(Ui.INK_1, 0.78 * a), Color(Gfx.TEXT, 0.9 * a), 9)


## A small line glyph per emote (the wedge's icon); the hovered one wiggles a little.
func _emote_glyph(kind: String, c: Vector2, s: float, col: Color, hov: float) -> void:
	var u := s / 2.0
	var w := maxf(1.4, s * 0.11)
	var wig := 0.0 if Ui.calm_motion or hov <= 0.0 else sin(hov * 10.0) * 0.12
	match kind:
		"party":      # a party popper with three bits flying out
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.9, u * 0.9), c + Vector2(-u * 0.1, -u * 0.15),
				c + Vector2(u * 0.15, u * 0.1)]), col)
			for i in 3:
				var d := Vector2.from_angle(-PI / 4 + (i - 1) * 0.55 + wig) * u * (0.75 + 0.15 * i)
				ci.draw_circle(c + Vector2(u * 0.15, -u * 0.2) + d, w * 0.9, col)
		"twirl":      # a spiral
			var pts := PackedVector2Array()
			for i in 22:
				var k := i / 21.0
				pts.append(c + Vector2.from_angle(k * TAU * 1.6 + wig * 4.0) * u * (0.1 + 0.85 * k))
			ci.draw_polyline(pts, col, w, true)
		"flex":       # a bent arm with a bicep bump
			ci.draw_polyline(PackedVector2Array([c + Vector2(-u * 0.9, u * 0.6), c + Vector2(u * 0.2, u * 0.6),
				c + Vector2(u * 0.55, -u * 0.5)]), col, w * 1.6, true)
			ci.draw_circle(c + Vector2(-u * 0.25, u * 0.25 - wig * u), u * 0.38, col)
			ci.draw_circle(c + Vector2(u * 0.6, -u * 0.7), u * 0.28, col)
		"slide":      # a shoe with speed lines behind it
			Ui.rrect(ci, Rect2(c + Vector2(-u * 0.3, u * 0.05), Vector2(u * 1.2, u * 0.55)), col, 3)
			for i in 3:
				var y := -u * 0.5 + i * u * 0.35
				ci.draw_line(c + Vector2(-u * 1.0 - wig * u, y + u * 0.2), c + Vector2(-u * 0.45, y + u * 0.2), col, w, true)
		"faint":      # a little ghost (the puff that floats up)
			ci.draw_circle(c + Vector2(0, -u * 0.2 - wig * u), u * 0.6, col)
			ci.draw_rect(Rect2(c + Vector2(-u * 0.6, -u * 0.2 - wig * u), Vector2(u * 1.2, u * 0.75)), col)
			for i in 3:
				ci.draw_circle(c + Vector2(-u * 0.4 + i * u * 0.4, u * 0.55 - wig * u), u * 0.2, col)
		"roll":       # an egg with a curved arrow round it
			ci.draw_set_transform(c, wig * 3.0, Vector2(0.8, 1.0))
			ci.draw_circle(Vector2.ZERO, u * 0.55, col)
			ci.draw_set_transform(Vector2.ZERO)
			ci.draw_arc(c, u * 0.95, -PI * 0.9, PI * 0.1, 14, col, w, true)
			var tip := c + Vector2.from_angle(PI * 0.1) * u * 0.95
			ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-u * 0.3, -u * 0.05), tip + Vector2(u * 0.3, -u * 0.05),
				tip + Vector2(0, u * 0.35)]), col)
		"sideeye":    # one narrowed eye glancing sideways
			ci.draw_arc(c, u * 0.9, PI * 1.15, PI * 1.85, 12, col, w, true)
			ci.draw_line(c + Vector2(-u * 0.95, u * 0.05), c + Vector2(u * 0.95, u * 0.05), col, w, true)
			ci.draw_circle(c + Vector2(u * (0.45 + wig), -u * 0.18), u * 0.24, col)
		"bonk":       # a mitt coming down with a bump of impact lines
			ci.draw_circle(c + Vector2(0, -u * 0.25 + wig * u), u * 0.5, col)
			ci.draw_line(c + Vector2(-u * 0.9, u * 0.75), c + Vector2(u * 0.9, u * 0.75), col, w, true)
			for sx in [-1.0, 1.0]:
				ci.draw_line(c + Vector2(sx * u * 0.55, u * 0.5), c + Vector2(sx * u * 0.95, u * 0.2), col, w, true)
		_:
			ci.draw_circle(c, u * 0.4, col)


var _kp_typed := ""
var _kp_at := -10.0
var _shake_off := 0.0


## Keypad overlay: what you've typed (as dots) on a little 3x4 pad. Digits go to the sim as
## input bits; the code itself is on the monitor / sticky note, never on this screen.
## The keypad key under a point (UI space), as a keycode for game._keypad_key: digits,
## BACKSPACE for CLR, ESCAPE for ESC; -1 off the keys. Touch taps (scripts/touch_controls.gd);
## the cells are the drawn keys plus the gaps between them, so a fingertip never misses.
func keypad_key_at(p: Vector2) -> int:
	var r := Rect2(W / 2.0 - 116, H / 2.0 - 176, 232, 330)
	var codes := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_BACKSPACE, KEY_0, KEY_ESCAPE]
	for i in 12:
		var b := Rect2(r.position + Vector2(28 + (i % 3) * 58, 107 + (i / 3) * 50), Vector2(58, 50))
		if b.has_point(p):
			return codes[i]
	return -1


func _draw_keypad(t: float) -> void:
	var kp: Dictionary = game._keypad_near()
	var r := Rect2(W / 2.0 - 116, H / 2.0 - 176, 232, 330)
	# feedback: a wrong code shakes the pad (a quick "no" headshake) and reddens the screen;
	# the right one pops "Open" with a green ring. Reduce motion: no shake, no ring.
	var bad := fx.since("kp_bad")
	var good := fx.since("kp_ok")
	var sx := 0.0
	if bad < 0.42 and not Ui.calm_motion:
		sx = sin(bad * 52.0) * 9.0 * (1.0 - bad / 0.42) * GameSettings.inst().shake_scale()
	if good < 0.55:
		var e := Ui.ease_out(good / 0.55)
		Ui.edge_glow(ci, Rect2(-W * 0.02, 0, W * 1.04, H), Color(Gfx.GOOD, 0.22 * (1.0 - e) * (0.4 if Gfx.calm_fx else 1.0)), 0.14)
		if not Ui.calm_motion:
			Ui.rrect(ci, r.grow(4.0 + 26.0 * e), Color(0, 0, 0, 0), 22.0 + 20.0 * e, Color(Gfx.GOOD, 0.8 * (1.0 - e)), 2.0)
	elif bad < 0.5:
		Ui.edge_glow(ci, Rect2(-W * 0.02, 0, W * 1.04, H), Color(Gfx.DANGER, 0.2 * (1.0 - bad / 0.5) * (0.4 if Gfx.calm_fx else 1.0)), 0.12)
	ci.draw_set_transform(Vector2(sx, 0))
	Ui.shadow(ci, r, 18, 30.0, 0.6, Vector2(0, 12))
	Ui.grad_rrect(ci, r, Color(0.2, 0.21, 0.25), Color(0.11, 0.115, 0.135), 18)
	ci.draw_style_box(Ui.box(Color(0, 0, 0, 0), 18, Color(1, 1, 1, 0.12), 1.0), r)
	var scr := Rect2(r.position + Vector2(18, 18), Vector2(r.size.x - 36, 48))
	Ui.rrect(ci, scr, Color(0.02, 0.06, 0.045), 8, Color(0, 0, 0, 0.7), 1)
	Ui.light(ci, scr.get_center(), scr.size * 0.6, Color(0.3, 1.0, 0.6, 0.08))
	var n := int(kp.get("len", 4))
	var typed: String = game.keypad_typed
	if typed != _kp_typed:
		_kp_typed = typed
		_kp_at = t
	var col := Color(0.6, 1.0, 0.8)
	if kp.get("solved", false):
		Ui.rrect(ci, scr, Color(Gfx.GOOD, 0.10 + 0.12 * clampf(1.0 - good / 0.5, 0.0, 1.0)), 8)
		Ui.scale_at(ci, scr.get_center(), 1.0 + 0.35 * Ui.bump(good, 0.4), Vector2(sx, 0))
		Ui.display_c(ci, scr.get_center(), "Open", 26, Gfx.GOOD)
		ci.draw_set_transform(Vector2(sx, 0))
	elif bad < 0.75 and typed.is_empty():
		Ui.rrect(ci, scr, Color(Gfx.DANGER, 0.16 * clampf(1.0 - (bad - 0.45) / 0.3, 0.0, 1.0)), 8)
		Ui.display_c(ci, scr.get_center(), "Wrong code", 22, Gfx.DANGER.lightened(0.25))
	else:
		for i in n:
			var p := scr.get_center() + Vector2((i - (n - 1) / 2.0) * 30, 0)
			if i < typed.length():
				Ui.glow(ci, Rect2(p - Vector2(3, 3), Vector2(6, 6)), 3, Color(col, 0.6), 6.0)
				ci.draw_circle(p, 6, col)
			else:
				ci.draw_line(p + Vector2(-8, 8), p + Vector2(8, 8), Color(col, 0.5), 2.0)
	# tries left: filled (GOOD) for each try remaining, hollow red for each one used
	var strikes := int(kp.get("strikes", 0))
	var ms := int(kp.get("max_strikes", 2))
	Ui.eyebrow(ci, Vector2(r.position.x + 22, r.position.y + 90), "TRIES LEFT" if ms - strikes > 1 else "LAST TRY, THEN POLICE", Gfx.TEXT_DIM.lightened(0.1) if ms - strikes > 1 else Gfx.DANGER.lightened(0.25))
	for i in ms:
		var dc := Vector2(r.end.x - 28 - (ms - 1 - i) * 18, r.position.y + 86)
		if i < ms - strikes:
			ci.draw_circle(dc, 5, Gfx.GOOD)
		else:
			var just: bool = i == ms - strikes and bad < 0.5      # the try just used pops as it breaks
			var pr := 4.5 * (1.0 + (0.6 * Ui.bump(bad, 0.4) if just else 0.0))
			ci.draw_arc(dc, pr, 0, TAU, 14, Gfx.DANGER.lightened(0.1), 1.6, true)
			ci.draw_line(dc + Vector2(-3, -3), dc + Vector2(3, 3), Gfx.DANGER.lightened(0.1), 1.4)
	var labels := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "ESC"]
	var fade := clampf(1.0 - (t - _kp_at) / 0.35, 0.0, 1.0)
	for i in 12:
		var b := Rect2(r.position + Vector2(32 + (i % 3) * 58, 112 + (i / 3) * 50), Vector2(50, 40))
		var fn: bool = labels[i].length() > 1          # CLR / ESC: function keys, darker
		var last: bool = typed.length() > 0 and labels[i] == typed[typed.length() - 1] and fade > 0.0
		Ui.rrect(ci, Rect2(b.position + Vector2(0, 3), b.size), Color(0, 0, 0, 0.45), 8)
		if last and not Ui.calm_motion:
			b.position.y += 2.5 * fade     # pressed: the key sinks onto its lip, then springs back
		var top_c := Color(0.36, 0.37, 0.42) if fn else Color(0.78, 0.79, 0.83)
		var bot_c := Color(0.26, 0.27, 0.31) if fn else Color(0.62, 0.63, 0.68)
		if last:
			top_c = top_c.lerp(Color(1, 0.93, 0.75), fade)
			bot_c = bot_c.lerp(Gfx.GOLD, fade)
		Ui.grad_rrect(ci, b, top_c, bot_c, 8)
		if fn:
			Gfx.text_c(ci, Gfx.caps(), b.get_center(), labels[i], 12, Color(0.92, 0.93, 0.96))
		else:
			Ui.display_c(ci, b.get_center(), labels[i], 22, Color(0.08, 0.08, 0.1))
	if Ui.compact:
		return      # (a phone: the pad's own keys are the buttons; no key plate under it)
	# the keys on a plate of their own under the pad (never floating over the 3D view)
	var keys := [["0-9", "Type"], ["BACKSPACE", "Clear"], ["ESC", "Close"]]
	var kw := -20.0
	for kk in keys:
		kw += Ui.key_hint_w(kk[0], kk[1], 12) + 20.0
	var hr := Rect2(r.get_center().x - kw / 2.0 - 16, r.end.y + 12, kw + 32, 38)
	ci.draw_set_transform(Vector2.ZERO)     # (the key plate never shakes)
	Ui.rrect(ci, hr, Color(Ui.INK_1, 0.9), hr.size.y / 2.0, Color(1, 1, 1, 0.08), 1)
	Ui.hint_row(ci, hr.position.x, Ui.hint_baseline(hr.get_center().y), hr.size.x, keys, 12, 20.0)


# ---------------------------------------------------------------- per-player overlay

var _cuffed_at := -1.0


## The nearest free live crewmate: [letter, metres] (["", 0] when none).
func _nearest_crewmate(me: Actor) -> Array:
	var best := ["", 0]
	var bd := INF
	for o in game.lives:
		if o == me or o.cuffed:
			continue
		var d: float = o.position.distance_to(me.position)
		if d < bd:
			bd = d
			best = [o.player, roundi(d / Level.TILE)]
	return best


## Parts of a player's overlay that only change with the game state (redrawn at SLOW_HZ).
func _draw_view_overlay_slow(v: PlayerView, t: float) -> void:
	var r: Rect2 = v.rect
	var c := r.get_center()
	var a: Actor = v.actor
	if a.cuffed:
		if _cuffed_at < 0.0:
			_cuffed_at = t
		var gs := GameSettings.inst()
		var small: bool = t - _cuffed_at > 2.5      # after a moment: a slim strip, out of the middle
		var cr := cuffed_rect(game, r, small)
		Ui.glow(ci, cr, 10, Color(Gfx.DANGER, 0.25), 14.0)
		Ui.rrect(ci, cr, Color(0.07, 0.02, 0.03, 0.88), 10, Color(Gfx.DANGER, 0.7), 1)
		var near := _nearest_crewmate(a)
		var held := CoopHud.cuffed_line(game.level, a)      # co-op: the time left before the guards take you
		var alone: bool = game.lives.size() <= 1 and game.ghosts.is_empty()     # solo, loop 1: nobody to come
		var rk: float = game.level.rescue_progress(a)
		if rk > 0.0:
			Ui.meter(ci, Rect2(cr.position.x + 16, cr.end.y - 7, cr.size.x - 32, 3), rk, Gfx.GOOD, Color(0, 0, 0, 0.5), true)
		if small and Touch.on:
			# a phone: no "I'm done" key (its DONE button is on screen); the words shrink, then wrap
			Ui.eyebrow(ci, Vector2(cr.position.x + 14, cr.get_center().y + 4), "CUFFED", Gfx.DANGER.lightened(0.25), 11)
			var s := cuffed_words(held, alone, true) \
				+ ("  ·  %s %d m away" % [near[0], near[1]] if near[0] != "" else "")
			var tx := cr.position.x + 22 + Ui.eyebrow_w("CUFFED", 11)
			var tw := cr.end.x - 12 - tx
			var fs := 12 if Gfx.text_w(Gfx.font(), s, 12) <= tw else 11
			if Gfx.text_w(Gfx.font(), s, fs) <= tw:
				ci.draw_string(Gfx.font(), Vector2(tx, cr.get_center().y + 5), s, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, Gfx.TEXT)
			else:
				ci.draw_multiline_string(Gfx.font(), Vector2(tx, cr.get_center().y - 2), s, HORIZONTAL_ALIGNMENT_LEFT, tw, 11, 2, Gfx.TEXT)
		elif not small and Touch.on:
			Ui.display_c(ci, cr.position + Vector2(cr.size.x / 2.0, 26), "Cuffed", 26, Gfx.DANGER.lightened(0.15))
			var sub := cuffed_words(held, alone, false)
			var sw := cr.size.x - 28.0
			if Gfx.text_w(Gfx.font(), sub, 13) <= sw:
				Gfx.text_c(ci, Gfx.font(), cr.position + Vector2(cr.size.x / 2.0, 56), sub, 13, Gfx.TEXT)
			else:
				ci.draw_multiline_string(Gfx.font(), cr.position + Vector2(14, 50), sub, HORIZONTAL_ALIGNMENT_CENTER, sw, 12, 3, Gfx.TEXT)
		elif small:
			Ui.eyebrow(ci, Vector2(cr.position.x + 16, cr.get_center().y + 4), "CUFFED", Gfx.DANGER.lightened(0.25), 12)
			var s := cuffed_words(held, alone, true) \
				+ ("  ·  %s %d m away" % [near[0], near[1]] if near[0] != "" else "")
			ci.draw_string(Gfx.font(), Vector2(cr.position.x + 24 + Ui.eyebrow_w("CUFFED", 12), cr.get_center().y + 5), s,
				HORIZONTAL_ALIGNMENT_LEFT, cr.size.x - 120 - Ui.eyebrow_w("CUFFED", 12), 12, Gfx.TEXT)
			Ui.key_hint(ci, Vector2(cr.end.x - 16 - Ui.key_hint_w(gs.hint("p1_done"), "I'm done", 12), Ui.hint_baseline(cr.get_center().y)),
				gs.hint("p1_done"), "I'm done", 12)
		else:
			Ui.display_c(ci, cr.position + Vector2(cr.size.x / 2.0, 26), "Cuffed", 26, Gfx.DANGER.lightened(0.15))
			var sub := cuffed_words(held, alone, false)
			Gfx.text_c(ci, Gfx.font(), cr.position + Vector2(cr.size.x / 2.0, 52), sub, 13, Gfx.TEXT)
			Ui.hint_row(ci, cr.position.x, cr.position.y + 78, cr.size.x,
				[[gs.hint("p1_done"), "I'm done"]] if alone else [[gs.hint("p1_use"), "Free (crewmate)"], [gs.hint("p1_done"), "I'm done"]], 12, 22.0)
	else:
		_cuffed_at = -1.0
	_draw_prompt(v, c)
	# controls: only during the first loop, fading out after ~12 s (not under an overlay)
	var show := _hints_k() if not Touch.on else 0.0
	var bar := _controls_bar(r)
	if show > 0.0 and bar.has_area():     # (no bar under a wheel, the lockpick, the keypad or the tablet)
		Ui.rrect(ci, bar, Color(Ui.INK_1, 0.78 * show), 12, Color(1, 1, 1, 0.07 * show), 1)
		var x := bar.position.x + 10
		for k in control_keys():
			x += Ui.key_hint(ci, Vector2(x, Ui.hint_baseline(bar.get_center().y, 11)), k[0], k[1], 11, show) + 12
	if a.held != null and game.get("tablet_up") != true:     # (hidden under the tablet, like the gadgets)
		_draw_carry_chip(v, a, bar)


## The first-loop controls bar: follows the bindings (Settings > Controls) and the device in use.
func control_keys() -> Array:
	var gs := GameSettings.inst()
	if game.level != null and game.level.rush:
		if game.rush_ui.guard():
			return [[gs.move_hint(), "Move"], [gs.hint("p1_sprint"), "Sprint"], [gs.hint("p1_throw"), "Freeze a thief"],
				[gs.hint("p1_ping"), "Ping (hold: wheel)"], [gs.hint("p1_emote"), "Emote"], [gs.hint("p1_tablet"), "Map (hold)"], [gs.hint("p1_camera"), "Camera"]]
		return [[gs.move_hint(), "Move"], [gs.hint("p1_sprint"), "Sprint"], [gs.hint("p1_use"), "Use"], [gs.hint("p1_throw"), "Throw / shove" if game.local_view().actor == null or game.local_view().actor.power != "bomber" else "Drop a bomb"],
			[game.rush_ui.back_key(), "Rewind"], [gs.hint("p1_ping"), "Ping (hold: wheel)"], [gs.hint("p1_emote"), "Emote"],
			[gs.hint("p1_tablet"), "Map (hold)"], [gs.hint("p1_camera"), "Camera"]]
	return [[gs.move_hint(), "Move"], [gs.hint("p1_sprint"), "Sprint"], [gs.hint("p1_use"), "Use"],
		[gs.hint("p1_throw"), "Throw / shove"], [gs.hint("p1_ping"), "Ping (hold: wheel)"],
		[gs.hint("p1_emote"), "Emote"], [gs.hint("p1_note"), "Echo note"], [gs.hint("p1_tablet"), "Map (hold)"], [gs.hint("p1_camera"), "Camera"], [gs.hint("p1_done"), "End loop"]]


## The first-loop controls bar above the timeline (empty once it has faded out).
func _controls_bar(r: Rect2) -> Rect2:
	if Touch.on:
		return Rect2()      # a phone: the touch buttons already say their names
	if _hints_k() <= 0.0 or game.lockpick != null or game.get("keypad_open") == true or game.get("tablet_up") == true \
			or game.get("ping_wheel") == true or game.get("emote_wheel") == true or game.get("note_wheel") == true:
		return Rect2()
	var total := -12.0
	for k in control_keys():
		total += Ui.key_hint_w(k[0], k[1], 11) + 12.0
	return Rect2(r.get_center().x - total / 2.0 - 12, r.end.y - 74, total + 22, 26)


## What you're holding: a small chip in the bottom-left corner above the timeline, so it
## never covers the item in your mittens (or the controls bar).
func _draw_carry_chip(v: PlayerView, a: Actor, avoid: Rect2) -> void:
	var r: Rect2 = v.rect
	var kind: String = a.held["kind"]
	var wt: float = Level.ITEMS.get(kind, {}).get("weight", 1.0) if not game.level.rush else Rush.speed(a)
	var value: int = int(Level.ITEMS.get(kind, {}).get("value", 0)) if not a.held.has("worth") else Rush.worth(a.held)
	var col: Color = Gfx.GOLD
	var label := Ui.cap(Level.item_name(kind))
	var vs := Progression.money(value) if value > 0 else ""
	var slow := "%d%% slower" % roundi((1.0 - wt) * 100.0) if wt < 0.99 else ""
	var tkey := GameSettings.inst().hint("p1_throw")
	var sub_w := (Gfx.text_w(Gfx.font(), slow, 12) + 14.0 if slow != "" else 0.0) + (0.0 if Touch.on else Ui.key_hint_w(tkey, "Throw", 12))
	var head_w := Gfx.text_w(Gfx.heading(), label, 15) + (Gfx.text_w(Gfx.display(), vs, 15) + 16.0 if vs != "" else 0.0)
	var w := maxf(maxf(head_w, sub_w), Ui.eyebrow_w("CARRYING")) + 48.0
	var chip := Rect2(r.position.x + EDGE, minf(r.end.y - 8.0, H - 46.0) - 58.0, w, 58)     # S4 clear of the timeline
	var cz: Rect2 = touch_zones().get("carry", Rect2())
	if cz.size.x > 0.0:      # a phone: the touch layout's corner for it (the right one when left-handed)
		w = minf(w, cz.size.x)
		chip = Rect2(cz.end.x - w if cz.get_center().x > W / 2.0 else cz.position.x, cz.position.y + 4.0, w, 58)
		avoid = Rect2()
	if avoid.size.x > 0.0 and chip.intersects(avoid.grow(4)):
		chip.position.y = avoid.position.y - 6.0 - chip.size.y
	Ui.shadow(ci, chip, 8, 12.0, 0.4, Vector2(0, 4))
	Ui.grad_rrect(ci, chip, Color(Ui.INK_2, 0.9), Color(Ui.INK_1, 0.92), 8)
	Ui.hfade(ci, Rect2(chip.position, Vector2(minf(w, 90), chip.size.y)), Color(col, 0.12))
	ci.draw_style_box(Ui.box(Color(0, 0, 0, 0), 8, Color(1, 1, 1, 0.08), 1.0), chip)
	# weight as three pips (heavier = more lit), the same accent for every item
	var heavy := clampi(roundi((1.0 - wt) * 6.0), 0, 3)
	for i in 3:
		var pr := Rect2(chip.position + Vector2(14, 40 - i * 7), Vector2(10, 5))
		Ui.rrect(ci, pr, Color(col, 0.9) if i < heavy else Color(1, 1, 1, 0.1), 1.5, Color(1, 1, 1, 0.0 if i < heavy else 0.3), 1.0)
	Ui.eyebrow(ci, chip.position + Vector2(34, 17), "CARRYING", Gfx.TEXT_DIM.lightened(0.1))
	ci.draw_string(Gfx.heading(), chip.position + Vector2(34, 35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.TEXT)
	if vs != "":
		Ui.display(ci, Vector2(chip.end.x - 14 - Gfx.text_w(Gfx.display(), vs, 15), chip.position.y + 35), vs, 15, col)
	var sx := chip.position.x + 34
	var sy := chip.position.y + 50
	if slow != "":
		ci.draw_string(Gfx.font(), Vector2(sx, sy), slow, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
		sx += Gfx.text_w(Gfx.font(), slow, 12) + 14.0
	if not Touch.on:      # (a phone has its own Throw button)
		Ui.key_hint(ci, Vector2(sx, sy), tkey, "Throw", 12)


## Parts that move with the camera or pulse (redrawn every frame).
func _draw_view_overlay_fast(v: PlayerView, t: float) -> void:
	var c := v.rect.get_center()
	var a: Actor = v.actor
	_draw_objective(v, t)
	CoopHud.draw_caught_marks(self, v, t)     # co-op: caught crewmates on the clock (scripts/coop_hud.gd)
	if v == game.local_view():
		CoopHud.draw_combo_toast(self, t)      # an echo combo just landed
	if not (Touch.on and a != null and a.cuffed):
		_draw_compass(v)     # (the police ETA lives in the top bar; a phone in cuffs: the Cuffed card sits there)
	# someone is watching you: a thin ring fills around the crosshair
	var watch := 0.0
	var watcher: Dictionary = {}
	for d in game.level.guards + game.level.cams:
		if d.get("watching") == a and float(d.get("sus", 0.0)) > watch:
			watch = d["sus"]
			watcher = d
	if watch > 0.0:
		var col := Gfx.GOLD.lerp(Gfx.DANGER.lightened(0.15), watch)
		ci.draw_arc(c, 26, 0, TAU, 48, Color(0, 0, 0, 0.35), 4.0)
		ci.draw_arc(c, 26, -PI / 2, -PI / 2 + TAU * watch, 48, col, 3.0)
		Gfx.pill(ci, c + Vector2(0, -46), "Detected" if watch > 0.8 else ("A camera sees you" if watcher in game.level.cams else "A guard sees you"), 12, Color(Ui.INK_1, 0.7), col, 8)
		# an arrow on the ring: which way the eyes are (up = ahead of you)
		var wa := wrapf((Vector2(watcher["pos"]) - a.position).angle() - v.yaw, -PI, PI) - PI / 2.0
		Ui.arrow_head(ci, c + Vector2.from_angle(wa) * 37.0, wa, 7.0, col)
	# frozen in a Night Cat's gaze, unseen: a calm pip says it's working (keep still)
	if a != null and unseen_by_cat(a):
		# (a phone: under the crosshair, clear of the twist chip and the tip cards at the top)
		_unseen_pip(c + Vector2(0, 24.0 if Ui.compact else (-46.0 if watch <= 0.0 else -72.0)))
	# crosshair: a small dot
	ci.draw_circle(c, 2.6, Color(0, 0, 0, 0.45))
	ci.draw_circle(c, 2.0, Color(1, 1, 1, 0.9))
	# the urgent clock's glow pulses here (every frame), not in the 20 Hz slow layer
	var remaining: int = maxi(game.loop_ticks - game.tick, 0)
	if remaining < 600 and game.state_name() == "PLAYING" and not Gfx.calm_fx:
		Ui.light(ci, Vector2(W - EDGE - 60, 35), Vector2(70, 30), Color(Gfx.DANGER, 0.1 + 0.08 * sin(t * 8.0)))


## True while `a` stands still inside a Night Cat's cone (it looks right at you, eyes open, not
## sniffing, not touching you) and it isn't noticing you: the freeze is working. Display only.
## The Cuffed card's rect in view `r`: the full card (92 tall, the first 2.5 s) or, `small`, the
## slim strip. Desktop: centred (the strip 150 px under the view's top). A phone or tablet: the
## same height, sized and moved (nearest that spot first, under the top bar, over the timeline)
## to the widest stretch no touch button or the stick reaches into (DesignHud.touch_circles):
## never under a button. Shared with DesignHud.cuff_strip (the tip cards dock around it).
static func cuffed_rect(game, r: Rect2, small: bool) -> Rect2:
	var c := r.get_center()
	var desk := Rect2(c.x - 260, r.position.y + 150, 520, 40) if small else Rect2(c.x - 260, c.y - 140, 520, 92)
	if not Touch.on or game == null or game.get("touch_ui") == null:
		return desk
	var dh = game.get("design_hud")
	var sz: Vector2 = dh.size if dh != null and dh.size.x > 0.0 else r.end
	var circles := DesignHud.touch_circles(game, sz, false)
	var h := desk.size.y
	var lo := r.position.y + 64.0
	var hi := r.end.y - h - 44.0
	var y0 := clampf(desk.position.y, lo, maxf(lo, hi))
	var best := Rect2()
	var best_w := -1.0
	for i in 160:
		var y := y0 + 4.0 * floorf((i + 1) / 2.0) * (1.0 if i % 2 == 1 else -1.0)
		if y < lo or y > maxf(lo, hi):
			continue
		var band := DesignHud.band_of(circles, sz, y, y + h)
		var w := minf(band.y - band.x, 520.0)
		var rr := Rect2(clampf(c.x - w * 0.5, band.x, band.y - w), y, w, h)
		if w >= minf(520.0, 360.0):
			return rr
		if w > best_w + 0.5:
			best_w = w
			best = rr
	return best if best_w > 0.0 else desk


## The Cuffed card's words: the co-op hold line if there is one; solo with no echo yet,
## nobody can come (so no "a crewmate can free you"). `small`: the slim strip's version.
static func cuffed_words(held: String, alone: bool, small: bool) -> String:
	if held != "":
		return held
	if small:
		return "Nobody can free you this loop" if alone else "Waiting for a crewmate or an echo"
	return "No crewmate or echo can free you this loop. End it and try again." if alone else "A crewmate or an echo can free you"


func unseen_by_cat(a: Actor) -> bool:
	var lv: Level = game.level
	if lv == null or not lv.has_cat or a.walking or a.cuffed or game.state_name() != "PLAYING":
		return false
	for g in lv.guards:
		if not GuardTypes.is_cat(g) or not GuardTypes.can_see(lv, g) or GuardTypes.sniffing(g) or g.get("watching") == a:
			continue
		if GuardTypes.in_whiskers(g, a.position):
			continue
		if lv._sees(g["pos"], DMath.angle(g["dir"]), float(g["fov"]), float(g["range"]), a.position):
			return true
	return false


const UNSEEN_COL := Color(0.72, 0.95, 0.45)     # (the night cat's twist colour, Twists.INFO)


## "Still · It can't see you": a closed eye and the words, in a soft pill (the cat's colour).
func _unseen_pip(p: Vector2) -> void:
	var txt := "Still  ·  It can't see you"
	var fs := 12
	var tw := Gfx.text_w(Gfx.bold(), txt, fs)
	var r := Rect2(p.x - (tw + 40.0) / 2.0, p.y - 12.0, tw + 40.0, 24.0)
	Ui.rrect(ci, r, Color(Ui.INK_1, 0.72), 12, Color(UNSEEN_COL, 0.55), 1)
	var e := r.position + Vector2(16, 12)
	# a closed eye: the lid's curve and three lashes
	ci.draw_arc(e + Vector2(0, -3), 7.0, deg_to_rad(25), deg_to_rad(155), 12, UNSEEN_COL, 1.8, true)
	for k in [-1, 0, 1]:
		var q := e + Vector2(k * 4.6, 3.2 - absf(k) * 1.0)
		ci.draw_line(q, q + Vector2(k * 1.4, 3.0), UNSEEN_COL, 1.4, true)
	ci.draw_string(Gfx.bold(), Vector2(r.position.x + 30, r.position.y + 16.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UNSEEN_COL.lightened(0.25), 0.95))


var marker_rect := Rect2()      # where the marker and its plate are (the Rush keeps its price tags off it)


## A marker floating over the objective (loot, then exit), clamped to the screen edge.
func _draw_objective(v: PlayerView, t: float) -> void:
	marker_rect = Rect2()
	var obj: Dictionary = game.objective(v)
	if obj.is_empty():
		return
	if not obj.has("pos") or obj.has("chip"):
		# nobody has seen the loot yet: a goal on a plate, no direction (scouting matters); or the
		# vault is shut: what opens it, and how far along the crew is (VaultEntry)
		if game.get("tablet_up") == true:
			return
		var y := v.rect.position.y + _top_stack_y() + 32.0
		var s := String(obj.get("chip", obj["label"]))
		var pw := Gfx.text_w(Gfx.bold(), s, 12) + 34.0
		var pr := Rect2(v.rect.get_center().x - pw / 2.0, y - 12, pw, 24)
		if game.design_hud != null and game.design_hud.under_tip(pr):
			return
		Ui.rrect(ci, pr, Color(Ui.INK_1, 0.72), 12, Color(obj["col"], 0.3), 1)
		var pulse := 0.6 + 0.4 * sin(t * 2.4)
		ci.draw_circle(pr.position + Vector2(13, 12), 3.0, Color(obj["col"], pulse))
		ci.draw_string(Gfx.bold(), pr.position + Vector2(22, 16.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(obj["col"], 0.95))
		for o in obj.get("also", []):      # the same lock's other switches somebody has seen: small and quiet
			var os: Vector3 = v.to_screen(o[0])
			if os.z > 0.0 and v.rect.grow(-60.0).has_point(Vector2(os.x, os.y)):
				var op := Vector2(os.x, os.y)
				var oc := Color(Gfx.GOLD, 0.6)
				ci.draw_polyline(PackedVector2Array([op + Vector2(0, -6), op + Vector2(5, 0), op + Vector2(0, 6), op + Vector2(-5, 0), op + Vector2(0, -6)]), oc, 1.25)
				Gfx.pill(ci, op + Vector2(0, 18), o[1], 11, Color(Ui.INK_1, 0.6), oc, 7)
		if not obj.has("pos"):
			return
	# behind a wall: at the doorway on the way there, with the distance on foot
	var walk := -1
	if v.actor != null and obj.has("p2"):
		var rt: Array = VaultEntry.route_memo(game.level, game.fog, v.actor.cell(), Level.cell_of(obj["p2"]))
		if rt[0] != Level.cell_of(obj["p2"]):
			obj = obj.duplicate()
			obj["pos"] = Heist3D.p3(Level.center(rt[0]), 1.4)
			walk = rt[1] * 2
	var s: Vector3 = v.to_screen(obj["pos"])
	# kept inside a 16:9 box centred on the view (ultrawide: not out at the far edges)
	var vr: Rect2 = v.rect
	var safe_w := minf(vr.size.x, vr.size.y * 16.0 / 9.0)
	var r := Rect2(vr.get_center().x - safe_w / 2.0, vr.position.y, safe_w, vr.size.y).grow(-40)
	var top := 50.0 if not obj.has("chip") else _top_stack_y() + 34.0      # (under the goal's own line)
	r.position.y += top
	r.size.y -= top + 90.0
	var p := Vector2(s.x, s.y)
	var off := false
	if s.z < 0.0:
		# behind you: at the side edge that is the shorter way to turn (never "up")
		var at3: Vector3 = obj["pos"]
		var turn := wrapf((Vector2(at3.x, at3.z) / Heist3D.S - v.actor.position).angle() - v.yaw, -PI, PI) if v.actor != null else 1.0
		p = r.get_center() + Vector2(2000.0 if turn >= 0.0 else -2000.0, 0)
		off = true
	if not r.has_point(p):
		off = true
		var cc := r.get_center()
		var d := p - cc
		var k := minf(absf(r.size.x / 2.0 / maxf(absf(d.x), 0.001)), absf(r.size.y / 2.0 / maxf(absf(d.y), 0.001)))
		p = cc + d * minf(k, 1.0)
	var col: Color = obj["col"]
	var dist: float = v.cam.global_position.distance_to(obj["pos"]) if walk < 0 else float(walk)
	var see := 1.0
	if game.level.rush and not off:      # (a guard coming down the corridor stands right behind this label: let him through)
		for g in game.level.guards:
			var gs: Vector3 = v.to_screen(Heist3D.p3(g["pos"], 1.0))
			if int(g["sleep_t"]) == 0 and gs.z > 0.0 and absf(gs.x - p.x) < 70.0 and absf(gs.y - p.y) < 70.0 and game.level._clear_line(v.actor.position, g["pos"]):
				see = 0.25
				break
	col.a *= see
	var pts := PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 0), p + Vector2(0, 8), p + Vector2(-7, 0), p + Vector2(0, -8)])
	ci.draw_polyline(pts, Color(0, 0, 0, 0.5 * see), 3.5)
	ci.draw_polyline(pts, col, 1.5)
	ci.draw_circle(p, 2.0, col)
	# label and distance on a small plate; the distance in tabular figures at a fixed width
	var label := String(obj["label"])
	var ds := "%d m" % int(dist)
	var lw := Gfx.text_w(Gfx.bold(), label, 12)
	var dw := Gfx.text_w(Gfx.bold(), "000 m", 12)
	var pr := Rect2(p.x - (lw + 10 + dw) / 2.0 - 8, p.y + 11, lw + 10 + dw + 16, 20)
	pr.position.x = clampf(pr.position.x, vr.position.x + 8.0, maxf(vr.position.x + 8.0, vr.end.x - pr.size.x - 8.0))     # (whole at the side edges)
	marker_rect = pr.merge(Rect2(p - Vector2(10, 10), Vector2(20, 20)))
	Ui.rrect(ci, pr, Color(Ui.INK_1, 0.7 * see), 10)
	ci.draw_string(Gfx.bold(), pr.position + Vector2(8, 14.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	ci.draw_string(Gfx.bold(), pr.position + Vector2(8 + lw + 10, 14.5), ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT, see))
	if off:
		var dir := (p - v.rect.get_center()).normalized()
		var tip := p + dir * 18
		ci.draw_colored_polygon(PackedVector2Array([tip, tip - dir * 9 + dir.orthogonal() * 5, tip - dir * 9 - dir.orthogonal() * 5]), col)


# ---------------------------------------------------------------- police & lock-picking

func _draw_police(t: float) -> void:
	var left: int = game.level.police_ticks
	if left <= 0:
		return
	# the edges of the screen pulse: red / blue in turn for 3 s (1.25 Hz, well under the 3 Hz
	# flash limit), then a slow red breath; Reduce flashing: only the slow breath, softer
	var full := Rect2(-W * 0.02, 0, W * 1.04, H)
	var strobe: bool = not Gfx.calm_fx and _police_at >= 0.0 and t - _police_at < 3.0
	var hit := clampf(1.0 - fx.since("alarm") / 0.6, 0.0, 1.0)     # the moment it is called: one strong beat
	if strobe:
		var ph := 0.5 + 0.5 * sin(t * TAU * 1.25)
		Ui.edge_glow(ci, full, Color(0.95, 0.22, 0.22, 0.30 * ph + 0.25 * hit), 0.15, Color(0.55, 1, 1, 1))
		Ui.edge_glow(ci, full, Color(0.3, 0.45, 1.0, 0.24 * (1.0 - ph)), 0.15, Color(0.55, 1, 1, 1))
	elif Gfx.calm_fx:
		Ui.edge_glow(ci, full, Color(Gfx.DANGER, 0.08 + 0.03 * sin(t * 1.2) + 0.08 * hit), 0.12, Color(0.4, 1, 1, 1))
	else:
		Ui.edge_glow(ci, full, Color(Gfx.DANGER, 0.11 + 0.05 * sin(t * 2.2)), 0.11, Color(0.4, 1, 1, 1))
	# the arrival time is in the top bar (POLICE)


## Spotted: a hard red pulse in from the screen edges (the middle stays clear to read) and a
## "!" that pops over the crosshair until the card comes in. Reduce flashing: one soft wash.
func _draw_spotted(t: float) -> void:
	var since: float = t - game.fx_spotted_at
	if since < 0.0 or since > 0.7:
		return
	var x := since / 0.7
	var full := Rect2(-W * 0.02, -H * 0.02, W * 1.04, H * 1.04)
	if Gfx.calm_fx:
		Ui.edge_glow(ci, full, Color(Gfx.DANGER, 0.22 * (1.0 - x)), 0.2)
	else:
		if since < 0.09:
			ci.draw_rect(Rect2(-W, -H, W * 3, H * 3), Color(Gfx.DANGER, 0.16 * (1.0 - since / 0.09)))
		Ui.edge_glow(ci, full, Color(Gfx.DANGER, 0.62 * (1.0 - x) * (1.0 - x)), 0.22 + 0.06 * Ui.ease_out(x))
	if since > 0.55 or game.local_view() == null:
		return
	var c: Vector2 = game.local_view().rect.get_center() + Vector2(0, -62)
	var a := clampf((0.55 - since) / 0.12, 0.0, 1.0)
	var s := 1.0 if Ui.calm_motion else lerpf(0.35, 1.0, Ui.ease_out_back(since / 0.2, 3.0))
	Ui.scale_at(ci, c, s)
	# the alarm burst (jagged, like the guards' "!" bubbles: a shape cue, not only red)
	ci.draw_colored_polygon(Ui.burst_pts(30.0, 23.0, c + Vector2(0, 2)), Color(0, 0, 0, 0.35 * a))
	ci.draw_colored_polygon(Ui.burst_pts(29.0, 22.0, c), Color(1, 1, 1, 0.9 * a))
	ci.draw_colored_polygon(Ui.burst_pts(26.0, 19.5, c), Color(Gfx.DANGER, a))
	Ui.display_c(ci, c + Vector2(0, 1), "!", 34, Color(1, 1, 1, a))
	ci.draw_set_transform(Vector2.ZERO)


## Between screens: a short wash that says what just happened (render only).
##   briefing -> heist: the lights come up from the dark; heist -> rewind: a cold ghost flash;
##   rewind -> briefing: the snap back; heist -> won: a warm gold flash.
## Reduce flashing keeps them faint; they are fades already, so Reduce motion changes nothing.
func _draw_transition(t: float) -> void:
	var since := fx.since("state")
	if since > 0.5:
		return
	var to: String = fx.value("state_to", "")
	var from: String = fx.value("state_from", "")
	var k := Ui.ease_out(since / 0.5)
	var full := Rect2(-W, -H, W * 3, H * 3)
	var soft := 0.35 if Gfx.calm_fx else 1.0
	if to == "PLAYING" and from == "BRIEFING":
		ci.draw_rect(full, Color(Ui.INK_0, 0.75 * (1.0 - k)))
	elif to == "REWIND":
		ci.draw_rect(full, Color(Gfx.GHOST_TINT, 0.28 * soft * (1.0 - k)))
	elif to == "BRIEFING" and from == "REWIND":
		ci.draw_rect(full, Color(Color(0.85, 0.95, 1.0), 0.32 * soft * (1.0 - k)))
	elif to == "WON":
		ci.draw_rect(full, Color(Gfx.GOLD, 0.2 * soft * (1.0 - k)))


func _draw_lockpick(t: float, lp: Lockpick) -> void:
	var c := Vector2(W / 2.0, H / 2.0 + 10)
	# a decaying random jolt (a pure sine at 60 fps aliases into a stutter)
	var shake_k := GameSettings.inst().shake_scale()     # Settings > Comfort > Screen shake
	_shake_off = randf_range(-1.0, 1.0) * lp.shake * 6.0 * shake_k if lp.shake > 0.01 and shake_k > 0.0 else 0.0
	var shake := Vector2(_shake_off, 0)
	var r := Rect2(c.x - 230, c.y - 126, 460, 252)
	ci.draw_rect(Rect2(-W, -H, W * 3, H * 3), Color(0, 0, 0, 0.35))
	var o := r.position + shake
	Ui.panel(ci, Rect2(o, r.size), 1, 1.0, Gfx.GOLD)
	Ui.eyebrow(ci, o + Vector2(28, 32), "THE SAFE", Color(Gfx.GOLD, 0.85))
	Ui.display(ci, o + Vector2(27, 60), "Crack it", 26, Gfx.TEXT)
	var mid := o.x + r.size.x / 2.0
	var pins_c := o.x + 316.0          # centred between the title block and the panel's right edge
	for i in Lockpick.PINS:
		var px := pins_c - (Lockpick.PINS - 1) * 22.0 + i * 44.0
		var set_pin := i < lp.pin
		var base := Rect2(px - 12, o.y + 24, 24, 46)
		Ui.rrect(ci, base, Color(0, 0, 0, 0.35), 5, Color(1, 1, 1, 0.06), 1)
		var ph := 16.0 if set_pin else 30.0
		var pr := Rect2(px - 7, o.y + 24 + (46 - ph) - (12 if set_pin else 0) - 2, 14, ph)
		var pc: Color = Gfx.GOOD if set_pin else (Gfx.GOLD if i == lp.pin else Color(0.45, 0.47, 0.52))
		if set_pin or i == lp.pin:
			Ui.glow(ci, pr, 3, Color(pc, 0.4), 6.0)
		Ui.rrect(ci, pr, pc, 3)
	var tr := Rect2(o.x + 40, o.y + 116, 380, 24)
	Ui.rrect(ci, tr, Color(0, 0, 0, 0.5), 6, Color(1, 1, 1, 0.1), 1)
	var zr := Rect2(tr.position.x + tr.size.x * (lp.zone - lp.width / 2.0), tr.position.y, tr.size.x * lp.width, tr.size.y)
	if not lp.blind:
		Ui.rrect(ci, zr, Color(Gfx.GOLD, 0.45 + 0.45 * lp.flash), 4)
	elif lp.flash > 0.0:
		Ui.rrect(ci, zr, Color(Gfx.GOLD, 0.6 * lp.flash), 4)
	var nx := tr.position.x + tr.size.x * lp.needle
	var ncol := Color.WHITE
	if lp.blind and lp.in_zone():
		ncol = Gfx.GOLD   # blind: the pick only "feels" the sweet spot
		ci.draw_rect(Rect2(nx - 8, tr.position.y, 16, tr.size.y), Color(Gfx.GOLD, 0.3))
	var nr := Rect2(nx - 1.5, tr.position.y - 6, 3, tr.size.y + 12)
	Ui.glow(ci, nr, 1.5, Color(ncol, 0.5), 6.0)
	Ui.rrect(ci, nr, ncol, 1.5)
	var me: Actor = game.local_view().actor
	var sp: Actor = game.level.spotter_for(me) if me != null else null
	var sy := o.y + 166
	var line := ""
	var bs := ""
	var bc := Gfx.GOOD
	if sp != null:
		bs = "SPOTTER: %s" % ("ECHO " + sp.tag if sp.is_ghost else "PLAYER " + sp.player)
		line = "The sweet spot is shown"
	else:
		bs = "CRACKING BLIND"
		bc = Gfx.DANGER.lightened(0.25)
		line = "The pick glows in the sweet spot"
	var bw := Ui.badge_w(bs, 11)
	var lw2 := Gfx.text_w(Gfx.font(), line, 12)
	var bx := mid - (bw + 10 + lw2) / 2.0
	Ui.badge(ci, Vector2(bx + bw / 2.0, sy), bs, bc, 11)
	ci.draw_string(Gfx.font(), Vector2(bx + bw + 10, sy + 4), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.15))
	if lp.done:
		Ui.display_c(ci, Vector2(mid, o.y + 214), "Open", 24, Gfx.GOOD)
	else:
		var gs := GameSettings.inst()
		Ui.rule(ci, Vector2(o.x + 46, o.y + 190), r.size.x - 92, Color(1, 1, 1, 0.07))
		Ui.hint_row(ci, o.x, o.y + 222, r.size.x, [[gs.hint("p1_use"), "Press in the sweet spot" if gs.using_pad else "Press (or click) in the sweet spot"],
			["ESC", "Give up"]], 12, 22.0)
		Gfx.text_c(ci, Gfx.font(), Vector2(mid, o.y + 240), "A miss drops a pin" if sp != null or game.level.terminals.is_empty()
			else "A miss drops a pin. Someone at the Security desk would show the spot", Ui.tmin(), Gfx.TEXT_DIM)


## Out of sync (net.gd): a plate with a warning glyph under the objective, sentence on two
## lines when it's long (the fix first, so it's what the eye lands on).
func _draw_desync(msg: String) -> void:
	var parts := msg.split(". ", false, 1)
	var l1: String = parts[0] + ("." if parts.size() > 1 else "")
	var l2: String = parts[1] if parts.size() > 1 else ""
	var w := maxf(Gfx.text_w(Gfx.bold(), l1, 13), Gfx.text_w(Gfx.font(), l2, 12)) + 58.0
	var h := 50.0 if l2 != "" else 34.0
	var r := Rect2(W / 2.0 - w / 2.0, 160, w, h)
	Ui.rrect(ci, r, Color(Ui.INK_1, 0.92), Ui.R_MD, Color(Gfx.DANGER, 0.7), 1.0)
	var gc := Vector2(r.position.x + 22, r.get_center().y)
	ci.draw_circle(gc, 9, Gfx.DANGER)
	Gfx.text_c(ci, Gfx.bold(), gc + Vector2(0, 0.5), "!", 13, Color.WHITE)
	ci.draw_string(Gfx.bold(), Vector2(r.position.x + 40, r.position.y + (21 if l2 != "" else 22)), l1, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
	if l2 != "":
		ci.draw_string(Gfx.font(), Vector2(r.position.x + 40, r.position.y + 39), l2, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.15))


func _draw_lobby(t: float) -> void:
	Ui.backdrop(ci, Rect2(0, 0, W, H), 0.97)     # opaque: the level never shows through around the lobby
	Ui.light(ci, Vector2(W / 2.0, H / 2.0 - 140), Vector2(520, 220), Color(Gfx.GOLD, 0.06))
	var hgt := 356.0
	if game.typing_ip:     # sized to the content: the box, a message, the keys
		hgt = 262.0 + (Gfx.font().get_multiline_string_size(game.lobby_msg, HORIZONTAL_ALIGNMENT_LEFT, 528, 13).y + 8.0 if game.lobby_msg != "" else 0.0)
	elif not game.net.active:
		hgt = 230.0
	var r := Rect2(OnlineHelp.lobby_x(game, W), H / 2.0 - 180, OnlineHelp.lobby_w(game, W), hgt)     # host: the invite card sits beside it
	_lobby_squeeze = 0.0
	if Ui.compact and r.position.y < 4.0:
		# a short phone screen (a browser bar showing): the card keeps to the screen, the seat rows
		# draw closer together, so its buttons are never cut off
		r.position.y = maxf(4.0, (H - hgt) / 2.0)
		if hgt > H - 8.0:
			_lobby_squeeze = hgt - (H - 8.0)
			r.size.y = H - 8.0
	var a := Ui.ease_out((Gfx.now() - _modal_t0("lobby", true)) / Ui.MED)
	r.position.y += (1.0 - a) * 12.0
	Ui.panel(ci, r, 1, a, Gfx.GOLD)
	var cx := r.get_center().x
	if game.typing_ip:
		Ui.eyebrow(ci, r.position + Vector2(36, 42), "ONLINE", Color(Gfx.GOLD, 0.85 * a))
		Ui.display(ci, r.position + Vector2(35, 76), "Join a friend", 32, Color(Gfx.TEXT, a))
		Ui.eyebrow(ci, r.position + Vector2(36, 120), "HOST IP ADDRESS", Color(Gfx.TEXT_DIM, a))
		var box := Rect2(r.position.x + 36, r.position.y + 132, r.size.x - 72, 52)
		Ui.rrect(ci, box, Color(0, 0, 0, 0.42 * a), 10, Color(1, 1, 1, 0.1 * a), 1)
		Ui.focus_ring(ci, box, 10, a, Gfx.DANGER if game.lobby_msg != "" else Ui.ACCENT)     # (red while the address failed)
		var caret_on := fmod(t, 1.0) < 0.55
		var tx := box.position.x + 18
		ci.draw_string(Gfx.bold(), Vector2(tx, box.get_center().y + 8), game.join_ip, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(Gfx.TEXT, a))
		if caret_on:
			var cxp := tx + Gfx.text_w(Gfx.bold(), game.join_ip, 24) + 3
			Ui.rrect(ci, Rect2(cxp, box.position.y + 13, 2, box.size.y - 26), Color(Gfx.GOLD, a), 1)
		if game.lobby_msg != "":
			ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 36, r.position.y + 208), game.lobby_msg,
				HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 72, 13, -1, Color(Gfx.DANGER.lightened(0.2), a))
		var keys: Array = [["ENTER", "Connect"], ["ESC", "Back"]]
		if GameSettings.inst().using_pad:
			keys = [["D-PAD ↑↓", "Digit"], ["D-PAD →", "Add"], ["BACKSPACE", "Delete"], ["ENTER", "Connect"], ["ESC", "Back"]]
		_mhits["lobby_keys"] = Ui.footer(ci, Rect2(r.position.x, r.end.y - 48, r.size.x, 48), keys, a)
		return
	if not game.net.active:
		Ui.eyebrow(ci, r.position + Vector2(36, 42), "ONLINE", Color(Gfx.GOLD, 0.85 * a))
		Ui.display(ci, r.position + Vector2(35, 76), "Joining", 32, Color(Gfx.TEXT, a))
		Ui.spinner(ci, Vector2(r.end.x - 60, r.position.y + 62), 14.0, a)
		ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 36, r.position.y + 124), game.lobby_msg.replace("...", "…"),
			HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 72, 15, -1, Color(Gfx.TEXT, a))
		_mhits["lobby_keys"] = Ui.footer(ci, Rect2(r.position.x, r.end.y - 48, r.size.x, 48), [["ESC", "Cancel"]], a)
		return
	_draw_lobby_seats(r)


var _lobby_squeeze := 0.0     # a short phone screen: px the crew lobby card gave up (_draw_lobby)
var _seat_seen := [false, false, false, false, false, false]
var _seat_at := [-10.0, -10.0, -10.0, -10.0, -10.0, -10.0]       # a player took the seat (its card flips in)
var _ready_seen := [false, false, false, false, false, false]
var _ready_at := [-10.0, -10.0, -10.0, -10.0, -10.0, -10.0]      # the seat readied up (the badge pops)
var _lobby_drawn := -10.0


## Lobby juice: notice joins and ready-ups (only changes seen while the lobby is up: opening
## it on a full room flips nothing).
func _lobby_watch(net: Net) -> void:
	var now := Gfx.now()
	var fresh := now - _lobby_drawn > 0.5
	_lobby_drawn = now
	for s in Net.MAX_SEATS:
		var taken: bool = net.seat_peer[s] != 0
		var rd: bool = taken and net.seat_ready[s]
		if taken and not _seat_seen[s] and not fresh:
			_seat_at[s] = now
		if rd and not _ready_seen[s] and not fresh:
			_ready_at[s] = now
		_seat_seen[s] = taken
		_ready_seen[s] = rd


## The crew lobby: 4 seats (shape, colour, name, ready, ping), the host's IP and the heist.
func _draw_lobby_seats(r: Rect2) -> void:
	var net: Net = game.net
	_lobby_watch(net)
	Ui.eyebrow(ci, r.position + Vector2(36, 42), "ONLINE  ·  %d / %d SEATS" % [net.occupied().size(), Net.MAX_SEATS],
		Color(Gfx.GOLD, 0.85))
	Ui.display(ci, r.position + Vector2(35, 76), "Crew lobby", 32, Gfx.TEXT)
	var sub: String = "" if net.is_host \
		else "%s  ·  Waiting for the host to pick a job" % Ui.fit(Gfx.font(), net.seat_label(net.local_idx, "Seat " + Gfx.SEATS[net.local_idx]), 12, 160.0)
	ci.draw_string(Gfx.font(), Vector2(r.end.x - 36 - Gfx.text_w(Gfx.font(), sub, 12), r.position.y + 74), sub,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
	for s in Net.MAX_SEATS:
		var p: String = Gfx.SEATS[s]
		var pitch := maxf(34.0, 42.0 - _lobby_squeeze * 0.25) * 4.0 / Net.MAX_SEATS
		var row := Rect2(r.position.x + 28, r.position.y + 104 - minf(8.0, _lobby_squeeze * 0.2) + s * pitch, r.size.x - 56, pitch - 4.0)     # S5 under the title, S2 apart
		var taken: bool = net.seat_peer[s] != 0
		var me: bool = s == net.local_idx
		# a join: the seat card flips over (a vertical squash through zero) to show the new face,
		# washed in the player's colour for a moment
		var js: float = Gfx.now() - _seat_at[s]
		var flip := 1.0
		if taken and js < 0.45 and not Ui.calm_motion:
			flip = absf(cos(clampf(js / 0.32, 0.0, 1.0) * PI)) if js < 0.32 else 1.0 + 0.06 * sin((js - 0.32) / 0.13 * PI)
			flip = maxf(flip, 0.04)
		var fdid := false
		if flip != 1.0:
			var fc := row.get_center()
			ci.draw_set_transform(Vector2(0, fc.y - fc.y * flip), 0.0, Vector2(1, flip))
			fdid = true
		if taken and js < 0.16 and not Ui.calm_motion:
			taken = false      # (the back of the card: still the open seat until it turns)
		Ui.rrect(ci, row, Color(1, 1, 1, 0.05 if taken else 0.018), 8, Color(1, 1, 1, 0.05) if not me else Color(0, 0, 0, 0), 1)
		if taken and js < 1.0:
			Ui.rrect(ci, row, Color(Gfx.PLAYER[p], 0.3 * (1.0 - clampf((js - 0.16) / 0.8, 0.0, 1.0))), 8)
		if me:
			Ui.focus_ring(ci, row, 8, 0.8, Gfx.PLAYER[p])
		if taken:
			Ui.hfade(ci, Rect2(row.position, Vector2(140, row.size.y)), Color(Gfx.PLAYER[p], 0.1))
		var cy := row.get_center().y
		Ui.crew_chip(ci, Vector2(row.position.x + 26, cy), p, 19.0, "live" if taken else "open", 1.0 if taken else 0.35)
		if not taken:
			ci.draw_string(Gfx.font(), Vector2(row.position.x + 50, cy + 5), "Open seat", HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
				Color(Gfx.TEXT_DIM, 0.85))
			if fdid:
				ci.draw_set_transform(Vector2.ZERO)
			continue
		var nm: String = Ui.fit(Gfx.bold(), String(net.seat_name[s]), 14, 220.0)
		ci.draw_string(Gfx.bold(), Vector2(row.position.x + 50, cy + 5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.TEXT)
		var bx := row.position.x + 50 + Gfx.text_w(Gfx.bold(), nm, 14) + 12
		for b in (["YOU"] if me else []) + (["HOST"] if s == 0 else []) + (["Relay"] if net.seat_relayed(s) else []):
			var bw := Ui.badge_w(b, 11)
			Ui.badge(ci, Vector2(bx + bw / 2.0, cy), b, Gfx.GOLD if b == "HOST" else (Gfx.TEXT_DIM if b == "Relay" else Gfx.PLAYER[p]), 11)
			bx += bw + 6
		var rd: bool = net.seat_ready[s] and int(net.seat_peer[s]) != -1
		var rs := "RECONNECTING" if int(net.seat_peer[s]) == -1 else ("READY" if rd else "NOT READY")     # (a held seat: net.gd)
		# ready: the badge pops, the tick draws itself in and a green ring pings out
		var rsn: float = Gfx.now() - _ready_at[s]
		var bc := Vector2(row.end.x - 16 - Ui.badge_w(rs, 11) / 2.0, cy)
		var rdid := Ui.scale_at(ci, bc, 1.0 + 0.35 * Ui.bump(rsn, 0.36)) if rd and not fdid else false
		var rb := Ui.badge(ci, bc, rs, Gfx.GOOD if rd else Gfx.TEXT_DIM, 11)
		Ui.unscale(ci, rdid)
		if rd:
			var ck := Vector2(rb.position.x - 12, cy)
			var cs := 3.5 * (1.0 + 0.5 * Ui.bump(rsn - 0.05, 0.36))
			Ui.check(ci, ck, cs, Gfx.GOOD, 1.6)
			if rsn < 0.5 and not Ui.lite:
				var re := Ui.ease_out(rsn / 0.5)
				ci.draw_arc(ck, 6.0 + 12.0 * re, 0, TAU, 20, Color(Gfx.GOOD, 0.7 * (1.0 - re)), 1.5, true)
		if s > 0:     # ping: signal bars (1-3) plus the number, not colour alone
			var pg: int = net.seat_ping[s]
			var bars := 3 if pg < 60 else (2 if pg < 120 else 1)
			var pc: Color = Gfx.GOOD if bars == 3 else (Gfx.GOLD if bars == 2 else Gfx.DANGER.lightened(0.2))
			var ms := "%d ms" % pg
			var mx := rb.position.x - 28 - Gfx.text_w(Gfx.font(), ms, 12)
			ci.draw_string(Gfx.font(), Vector2(mx, cy + 5), ms, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.15))
			for i in 3:
				ci.draw_rect(Rect2(mx - 20 + i * 5, cy + 4 - (i + 1) * 3.5, 3, (i + 1) * 3.5), pc if i < bars else Color(1, 1, 1, 0.15))
		if fdid:
			ci.draw_set_transform(Vector2.ZERO)
	var hy := r.position.y + 290 - _lobby_squeeze
	var cx_l := r.get_center().x
	var picks: bool = game.get("lobby_mode") == Modes.STANDARD     # daily / weekly / spree set the job themselves
	if net.is_host and picks:
		var txt := _choice_text(game.choice_job(title_sel))
		var tw := Gfx.text_w(Gfx.heading(), txt, 14)
		var cx := r.get_center().x
		Ui.chevron(ci, Vector2(cx - tw / 2.0 - 20, hy - 5), -1.0, Gfx.GOLD)
		ci.draw_string(Gfx.heading(), Vector2(cx - tw / 2.0, hy), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.GOLD)
		Ui.chevron(ci, Vector2(cx + tw / 2.0 + 20, hy - 5), 1.0, Gfx.GOLD)
	if game.lobby_msg != "":
		Gfx.text_c(ci, Gfx.font(), Vector2(r.get_center().x, hy + 22), game.lobby_msg.replace("...", "…"), 12, Gfx.GOLD.lightened(0.1))
	ModesHud.draw_lobby_mode(ci, game, Vector2(r.end.x - 36, r.position.y + 38), true)     # inside the panel, top right
	var keys: Array = [["W / S", "Mode"], ["A / D", "Difficulty"], ["H", "Job board"], ["ENTER", "Start"], ["ESC", "Menu"]] if net.is_host \
		else [["ENTER", "Not ready" if net.seat_ready[net.local_idx] else "Ready"], ["ESC", "Menu"]]
	if net.is_host and not picks:
		keys.remove_at(1)
		Gfx.text_c(ci, Gfx.font(), Vector2(r.get_center().x, hy - 4), "The %s sets the job and its difficulty." %
			String(Modes.MODE_INFO[game.lobby_mode]["name"]).to_lower(), 12, Gfx.TEXT_DIM)
	_mhits["lobby_keys"] = Ui.footer(ci, Rect2(r.position.x, r.end.y - 48, r.size.x, 48), keys)
	if net.is_host and picks:
		var txt := _choice_text(game.choice_job(title_sel))
		var tw := Gfx.text_w(Gfx.heading(), txt, 14)
		_mhits["lobby_job"] = [[Rect2(cx_l - tw / 2.0 - 32, hy - 18, 24, 26), -1], [Rect2(cx_l + tw / 2.0 + 8, hy - 18, 24, 26), 1]]
	else:
		_mhits.erase("lobby_job")


# ---------------------------------------------------------------- banners & cards

func _draw_go_banner(t: float) -> void:
	var since: float = t - game.fx_turn_start
	if since > 1.2:
		return
	var a := clampf((1.2 - since) * 2.5, 0.0, 1.0) * Ui.ease_out(since / 0.15)
	var frozen: bool = game.freeze_ticks > 0
	var c := Vector2(W / 2.0, H / 2.0 - 40)
	var rush: bool = game.level != null and game.level.rush
	if rush and game.rush_ui.guard():
		return      # (a guard player has the head start's own countdown there)
	var txt := ("LOOP %d" % game.loop_no if not rush else "READY") if frozen else "GO"
	var grow := Ui.ease_out(since / 0.5)
	Ui.rule(ci, Vector2(c.x - 120 - 80 * grow, c.y - 40), 240 + 160 * grow, Color(Gfx.GOLD, 0.7 * a), 2.0)
	Ui.rule(ci, Vector2(c.x - 120 - 80 * grow, c.y + 38), 240 + 160 * grow, Color(Gfx.GOLD, 0.7 * a), 2.0)
	Ui.light(ci, c, Vector2(240, 70), Color(0, 0, 0, 0.35 * a))
	Ui.display_c(ci, c + Vector2(0, 2), txt, 56, Color(0, 0, 0, 0.4 * a))
	Ui.display_c(ci, c, txt, 56, Color(Gfx.TEXT, a))
	if frozen and not rush:
		var sub := "%d live  ·  %d echo%s" % [game.lives.size(), game.ghosts.size(), "" if game.ghosts.size() == 1 else "es"]
		Gfx.text_c(ci, Gfx.caps(), c + Vector2(0, 58), sub.to_upper(), Ui.tmin(), Color(Gfx.GHOST_TINT, a))
		# this loop's echoes step in, one pop each (newest last), under the count
		var recs: Array = game.recordings.slice(maxi(0, game.recordings.size() - 6))
		var n := recs.size()
		var cw := 56.0
		for i in n:
			var at := 0.1 + i * 0.07
			var ka := Ui.ease_out((since - at) / 0.2)
			if ka <= 0.0:
				continue
			var cc := Vector2(c.x + (i - (n - 1) / 2.0) * (cw + 8.0), c.y + 88)
			if once(["go_chip", game.loop_no, game.fx_turn_start, i]):
				fx.burst(cc, 4, Gfx.GHOST_TINT, 60.0, "dot")
			Ui.scale_at(ci, cc, 1.0 + 0.35 * Ui.bump(since - at, 0.34))
			_echo_pill(cc, recs[i], ka * a, cw)
			ci.draw_set_transform(Vector2.ZERO)


func _draw_rewind(t: float) -> void:
	var k: float = game.rewind_progress()
	var since := fx.since("state")
	var full := Rect2(-W, -H, W * 3, H * 3)
	var calm := Ui.calm_motion
	ci.draw_rect(full, Color(0.15, 0.35, 0.6, 0.12))
	# the tape frame: a cold glow on the edges, strongest as the rewind starts
	Ui.edge_glow(ci, Rect2(-W * 0.02, 0, W * 1.04, H), Color(Gfx.GHOST_TINT, 0.18 + 0.1 * (1.0 - k)), 0.18)
	var c := Vector2(W / 2.0, H / 2.0)
	if not calm:
		# shimmer: a soft band of light sweeps right to left (time running backwards), and the
		# scanlines run upwards
		var bx := W * 1.15 - fmod(since * 0.9, 1.0) * W * 1.5
		Ui.hfade(ci, Rect2(bx, 0, 140, H), Color(Gfx.GHOST_TINT, 0.10))
		Ui.hfade(ci, Rect2(bx - 140, 0, 140, H), Color(Gfx.GHOST_TINT, 0.10), true)
		for i in 10:
			var y := fposmod(i * 67.0 - t * 260.0, H)
			if absf(y - (c.y + 20)) < 70.0:
				continue      # (no scanlines through the title and its subtitle)
			ci.draw_rect(Rect2(0, y, W, 1), Color(0.6, 0.85, 1, 0.08))
	Ui.light(ci, c, Vector2(320, 100), Color(0, 0.02, 0.06, 0.45))
	# the word, with two offset ghost copies drifting apart and together (an echo of itself)
	var wc := c + Vector2(14, 0)
	if not calm:
		var d := 3.0 + 2.0 * sin(t * 7.0)
		Ui.display_c(ci, wc + Vector2(-d, 0), "REWIND", 56, Color(0.45, 0.85, 1.0, 0.35))
		Ui.display_c(ci, wc + Vector2(d, 0), "REWIND", 56, Color(1.0, 0.55, 0.8, 0.22))
	Ui.display_c(ci, wc, "REWIND", 56, Color.WHITE)
	# a little rewind dial left of the word: the hand runs backwards with the tape
	var dc := Vector2(wc.x - Gfx.text_w(Gfx.display(), "REWIND", 56) / 2.0 - 34.0, c.y)
	ci.draw_circle(dc, 19, Color(Ui.INK_1, 0.75))
	ci.draw_arc(dc, 19, 0, TAU, 32, Color(Gfx.GHOST_TINT, 0.9), 2.0, true)
	ci.draw_arc(dc, 19, -PI / 2, -PI / 2 - TAU * k, 32, Color.WHITE, 3.0, true)
	var hand := -PI / 2 - TAU * k * (1.0 if calm else 3.0)
	ci.draw_line(dc, dc + Vector2.from_angle(hand) * 12.0, Color.WHITE, 2.5, true)
	ci.draw_circle(dc, 2.5, Color.WHITE)
	Ui.arrow_head(ci, dc + Vector2(-27, 0), PI, 5.0, Color(Gfx.GHOST_TINT, 0.6 + 0.4 * sin(t * 6.0)))
	# the subtitle on its own dark plate (it was thin grey text over a bright floor)
	var sub := "Your runs become echoes that join the crew"
	var fresh: Array = []
	if not game.recordings.is_empty():
		var last: Dictionary = game.recordings[-1]
		sub = "Loop %d saved as Echo %s  ·  It joins the crew next loop" % [int(last["loop"]), game.ghost_tag(last)]
		for rec in game.recordings:
			if int(rec["loop"]) == int(last["loop"]):
				fresh.append(rec)
		if fresh.size() > 1:
			sub = "Loop %d saved: %d new echoes join the crew next loop" % [int(last["loop"]), fresh.size()]
	var sw := Gfx.text_w(Gfx.font(), sub, 13) + 32.0
	Ui.rrect(ci, Rect2(c.x - sw / 2.0, c.y + 30, sw, 26), Color(Ui.INK_1, 0.82), 13)
	Gfx.text_c(ci, Gfx.font(), c + Vector2(0, 43), sub, 13, Color(1, 1, 1, 0.92))
	Ui.meter(ci, Rect2(c.x - 140, c.y + 70, 280, 3), k, Color.WHITE, Color(1, 1, 1, 0.15), true)
	# the new echoes, one chip each, popping in as the tape winds back
	var n := fresh.size()
	var cw := 64.0
	for i in n:
		var rec: Dictionary = fresh[i]
		var at := 0.25 + i * 0.12
		var ka := Ui.ease_out((since - at) / 0.25)
		if ka <= 0.0:
			continue
		var cc := Vector2(c.x + (i - (n - 1) / 2.0) * (cw + 10.0), c.y + 98)
		var sc := 1.0 + 0.3 * Ui.bump(since - at, 0.36)
		if once(["rw_chip", game.loop_no, i]):
			fx.burst(cc, 5, Gfx.GHOST_TINT, 70.0, "dot")
		Ui.scale_at(ci, cc, sc)
		_echo_pill(cc, rec, ka, cw)
		ci.draw_set_transform(Vector2.ZERO)


## A new echo as a pill: its trail glyph and tag ("A1") in the seat's colour, ghost-tinted.
func _echo_pill(c: Vector2, rec: Dictionary, a: float, w := 64.0) -> void:
	var col: Color = Gfx.PLAYER.get(rec["player"], Gfx.TEXT).lerp(Gfx.GHOST_TINT, 0.3)
	var r := Rect2(c - Vector2(w / 2.0, 13), Vector2(w, 26))
	Ui.rrect(ci, r, Color(Ui.INK_1, 0.88 * a), 13, Color(col, 0.85 * a), 1.5)
	Ui.echo_glyph(ci, r.position + Vector2(17, 13), 13, Color(col, a))
	ci.draw_string(Gfx.bold(), r.position + Vector2(29, 17.5), game.ghost_tag(rec), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(col.lightened(0.2), a))


func once(key) -> bool:
	return fx.once(key)


func _card_rect(t: float, height: float) -> Rect2:
	var since: float = t - game.fx_card_at
	var e := Ui.ease_out(since / 0.28)
	if Ui.compact:      # a phone: centred on the short screen (the top bar steps aside, _result_card_up)
		return Rect2(W / 2.0 - 300, roundf((H - height) / 2.0) + (1.0 - e) * 18.0, 600, height)
	return Rect2(W / 2.0 - 300, H * 0.64 - height / 2.0 + (1.0 - e) * 18.0, 600, height)


## A win / fail / out-of-loops card up (after the end scene): the top bar, the mode chips and
## the timeline aren't drawn behind it (frozen at the escape moment they'd read "HAUL $0" or
## the last police seconds beside the card's real take; a phone also needs the screen's height).
func _result_card_up() -> bool:
	return game.state_name() in ["WON", "FAILED", "OUT_OF_TURNS"] and not game.crew_beat_on()


func _card_frame(t: float, r: Rect2, accent: Color) -> float:
	var since: float = t - game.fx_card_at
	var a := Ui.ease_out(since / 0.25)
	Ui.vfade(ci, Rect2(-W, H * 0.3, W * 3, H * 0.7 + H), Color(Ui.SCRIM, 0.7 * a), true)
	Ui.panel(ci, r, 1, a, accent)
	return a


func _draw_keys(left: Vector2, keys: Array, width: float) -> void:
	Ui.hint_row(ci, left.x, left.y, width, keys, 12, 22.0)


func _draw_card(t: float, title: String, accent: Color, body: String, keys: Array) -> void:
	var r := _card_rect(t, 220)
	var a := _card_frame(t, r, accent)
	Ui.stamp(ci, Vector2(r.get_center().x, r.position.y + 6), title, accent, t - game.fx_card_at - 0.12, 40, -0.06)
	ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 44, r.position.y + 82), body, HORIZONTAL_ALIGNMENT_CENTER,
		r.size.x - 88, 14, -1, Color(Gfx.TEXT, a))
	_mhits["card_keys"] = Ui.footer(ci, Rect2(r.position.x, r.end.y - 50, r.size.x, 50), keys, a)


func _draw_briefing(t: float) -> void:
	var lv: Dictionary = game.level.def
	var since: float = t - game.fx_card_at
	var e := Ui.ease_out(since / 0.3)
	var r := Rect2(24 - (1.0 - e) * 30.0, 20, 390, 584)
	if Ui.compact:      # a phone: the card runs the screen's height; Mastery / Loadout are tabs
		r = Rect2(12 - (1.0 - e) * 30.0, 8, clampf(W * 0.47, 330.0, 420.0), H - 16)
	Ui.panel(ci, r, 1, e, Gfx.GOLD)
	Ui.dossier_tab(ci, r, e, crew_cols(), Gfx.GOLD)     # the job's folder, a stripe per seat at the table
	var x := r.position.x + 28
	var y := r.position.y + 38
	var mode := "SOLO" if game.is_solo() else "CREW OF %d" % game.players.size()
	if game.net.active:
		mode = "ONLINE  ·  YOU ARE %s" % Gfx.SEATS[game.net.local_idx]
		if game.net.relayed_count() > 0:
			mode += "  ·  RELAY"
	Ui.eyebrow(ci, Vector2(x, y), "%s  ·  %s" % [game.job_label(game.level_index).to_upper(), mode], Color(Gfx.GOLD, 0.85 * e))
	Ui.stars(ci, Vector2(r.end.x - 72, y - 4), game.best_stars(game.level_index), 7.0, 17.0, e)
	y += 42
	var title := _level_title()
	var fs := 34
	while fs > 22 and Gfx.text_w(Gfx.display(), title, fs) > r.size.x - 56:
		fs -= 1
	title = Ui.fit(Gfx.display(), title, fs, r.size.x - 56)
	Ui.display(ci, Vector2(x - 1, y), title, fs, Color(Gfx.TEXT, e))
	y += 16
	# where this loop sits in the heist: the same bar as the top bar, the par marked
	_loop_bar(Rect2(x, y + 4, 150, 6), e)
	var final: bool = game.loop_no >= game.max_loops()
	var ll := ("FINAL LOOP (%d OF %d)" if final else "LOOP %d OF %d") % [game.loop_no, game.max_loops()] + "  ·  PAR %d" % game.par()
	ci.draw_string(Gfx.caps(), Vector2(x + 164, y + 11), ll, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		Color(Gfx.DANGER.lightened(0.25) if final else Gfx.TEXT_DIM.lightened(0.1), e))
	y += 30
	var goal := Rect2(x - 10, y, r.size.x - 36, 30)
	Ui.rrect(ci, goal, Color(Gfx.GOOD, 0.09 * e), 8, Color(Gfx.GOOD, 0.25 * e), 1)
	ci.draw_arc(goal.position + Vector2(16, 15), 4.5, 0, TAU, 16, Color(Gfx.GOOD, e), 1.6, true)      # (still to do: a tick read as done)
	ci.draw_string(Gfx.bold(), goal.position + Vector2(30, 20), _goal_text(String(lv["goal"])), HORIZONTAL_ALIGNMENT_LEFT, goal.size.x - 40, 13,
		Color(Gfx.GOOD.lightened(0.15), e))
	y += 40
	y += TwistsHud.draw_briefing(ci, game, Vector2(x - 10, y), r.size.x - 36, e)     # the heist twist, if any (twists_hud.gd)
	y += 12
	Ui.eyebrow(ci, Vector2(x, y), "INTEL", Color(Gfx.TEXT_DIM, e))
	y += 18
	# the how-echoes-work line only on the first heist (or when the crew changed): later briefings stay lean
	var crew_changed: bool = game.players.size() != game.level.crew_size
	var teach: bool = crew_changed or game.level_index == 0
	var crew_top := r.end.y - (218.0 if teach else 168.0)
	var gh = game.prog.gear_hud if game.prog != null else null
	if Ui.compact:      # (a phone: no crew block; the intel runs down to the button)
		crew_top = r.end.y - (150.0 if gh != null and gh.can_edit() else 112.0)
	elif game.is_solo() and not teach:     # short solo intel: the crew follows it (no empty gap)
		crew_top = minf(crew_top, y + _paras_h(String(lv["hint"]).trim_prefix("Intel: ").split("\n", false), r.size.x - 56, 13) + 30.0)
	# the whole intel always fits: the text steps down a size rather than lose its last line
	var avail := crew_top - 6.0 - y
	# one paragraph per intel line, S2 apart (a wrapped line never reads as the next item)
	var ifs := 13
	var hint := String(lv["hint"]).trim_prefix("Intel: ")     # (already under an INTEL heading)
	var paras := (hint.left(1).to_upper() + hint.substr(1)).split("\n", false)
	var iw := r.size.x - 56
	while ifs > (12 if Ui.compact else 11) and _paras_h(paras, iw, ifs) > avail:
		ifs -= 1
	var ic := Color(Gfx.TEXT_DIM.lightened(0.12), e)
	if Ui.compact:      # (a phone: room for a line saying where the rest is)
		crew_top -= 18.0
	var clipped := false
	for para in paras:
		var ph := Gfx.font().get_multiline_string_size(para, HORIZONTAL_ALIGNMENT_LEFT, iw, ifs).y
		var lines := mini(int((crew_top - 6.0 - y) / Gfx.font().get_height(ifs)), int(ph / Gfx.font().get_height(ifs) + 0.5))
		if lines < int(ph / Gfx.font().get_height(ifs) + 0.5):
			clipped = true
		if lines < 1:
			break
		ci.draw_multiline_string(Gfx.font(), Vector2(x, y), para, HORIZONTAL_ALIGNMENT_LEFT, iw, ifs, lines, ic)
		y += ph + Ui.S2
	y = crew_top
	if Ui.compact:
		if clipped:
			ci.draw_string(Gfx.font(), Vector2(x, crew_top + 8), "The rest is in the Intel tab", HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Color(Gfx.GOLD, 0.85 * e))
		_briefing_buttons_compact(t, r, x, e, gh)
		if brief_tab == 3:
			_brief_intel_compact(r, paras, e)
		return
	Ui.rule(ci, Vector2(x, y), r.size.x - 56, Color(1, 1, 1, 0.1 * e))
	y += 26
	Ui.eyebrow(ci, Vector2(x, y), "THIS LOOP'S CREW", Color(Gfx.TEXT_DIM, e))
	if not game.ghosts.is_empty():     # on the eyebrow line, right-aligned: never wraps into the button
		var ew := Gfx.text_w(Gfx.bold(), "Echoes", 12) + Gfx.text_w(Gfx.bold(), str(game.ghosts.size()), 12) + 34.0
		Ui.count_chip(ci, Vector2(r.end.x - 28 - ew, y - 16), 24.0, "Echoes", game.ghosts.size(), Gfx.GHOST_TINT, e)
	y += 24
	var cx := x
	var many: bool = game.lives.size() > 2
	for a in game.lives:
		var you: bool = (game.net.active and a.player == Gfx.SEATS[game.net.local_idx]) or game.is_solo()
		var name: String = "You" if you else ("Seat " + a.player if many else "Player " + a.player)
		if game.net.active and not you and a.player in Gfx.SEATS:
			var nm := String(game.net.seat_name[Gfx.SEATS.find(a.player)])
			if nm != "":
				name = nm
		if not you:
			name = Ui.fit(Gfx.bold(), name, 13, 56.0 if many else 150.0)     # a 16-letter name never runs off
		Ui.crew_chip(ci, Vector2(cx + 11, y - 5), a.player, 22.0, "live", e)
		ci.draw_string(Gfx.bold(), Vector2(cx + 30, y), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Gfx.TEXT, e))
		cx += 30 + Gfx.text_w(Gfx.bold(), name, 13) + (14 if many else 20)
	y += 30
	var expl := "Everyone plays at the same time. When the loop ends, the level rewinds and each of you leaves an echo that repeats your moves exactly." \
		if game.ghosts.is_empty() else "Echoes replay their last run exactly (routes on the map). They can't react, so plan around them."
	if game.is_solo() and game.ghosts.is_empty():
		expl = "Play a loop. When it ends, the level rewinds and your echo repeats everything you did, so next loop you have help."
	if game.players.size() != game.level.crew_size:
		expl = "The crew changed since this heist started (planned for %d). Press %s to restart it for %d players." % [
			game.level.crew_size, GameSettings.inst().menu_glyph("R"), game.players.size()]
	if teach:
		ci.draw_multiline_string(Gfx.font(), Vector2(x, y), expl, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 56, 12, 3, Color(Gfx.TEXT_DIM, e))
	# echo-tech editing (Echo Trim / Delay Line): its own row, so a gamepad player finds the
	# L-stick click (it used to be only a small chip on the loadout card)
	if gh != null and gh.can_edit():
		var trim: bool = game.level.gear.echo_id() == "echo_trim"
		var cap := ("Click to edit echoes (%s)" if GameSettings.inst().using_pad else "Edit echoes (%s)") % ("Echo Trim" if trim else "Delay Line")
		Ui.rrect(ci, Rect2(x - 4, r.end.y - 122, r.size.x - 48, 30), Color(Gfx.GHOST_TINT, 0.10 * e), 8)
		Ui.key_hint(ci, Vector2(x + 6, r.end.y - 102), "T", cap, 12, e)
	# actions: the primary one as a button, the rest as hints
	var btn := Rect2(x - 4, r.end.y - 84, r.size.x - 48, 40)
	var pulse := 0.5 + 0.5 * sin(t * 3.0)
	Ui.glow(ci, btn, 10, Color(Gfx.GOLD, (0.18 + 0.12 * pulse) * e), 14.0)
	Ui.grad_rrect(ci, btn, Color(Ui.ACCENT_HI, e), Color(Gfx.GOLD, e), 10)
	var lab := "Start loop %d" % game.loop_no
	var kw := Ui.key_hint_w("ENTER", "", 12)
	var lw := Gfx.text_w(Gfx.heading(), lab, 16)
	var bx := btn.get_center().x - (kw + 10 + lw) / 2.0
	Ui.keycap(ci, Vector2(bx, btn.get_center().y + 5), GameSettings.inst().menu_glyph("ENTER"), 12, e)
	ci.draw_string(Gfx.heading(), Vector2(bx + kw + 10, btn.get_center().y + 6), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
		Color(Ui.ACCENT_INK, e))
	var keys: Array = [["[ ]", "Change heist"], ["O", "Settings"]]
	if game.loop_no > 1:     # nothing to undo before the first loop
		keys.push_front(["BACKSPACE", "Undo"])
	_mhits["card_keys"] = Ui.hint_row(ci, r.position.x, r.end.y - 20, r.size.x, keys, 11, 18.0, e)
	_mhits["card_keys"].append([btn, "ENTER"])


## The phone briefing's foot: the Start button (46 px), the action pills under it, and the
## Mastery / Loadout tabs bottom right (each opens its panel over the map; tap again to close).
var brief_tab := 0


func _briefing_buttons_compact(t: float, r: Rect2, x: float, e: float, gh) -> void:
	if gh != null and gh.can_edit():
		var trim: bool = game.level.gear.echo_id() == "echo_trim"
		var er := Rect2(x - 4, r.end.y - 144, r.size.x - 48, 40)
		Ui.rrect(ci, er, Color(Gfx.GHOST_TINT, 0.12 * e), 8)
		Gfx.text_c(ci, Gfx.bold(), er.get_center(), "Edit echoes (%s)" % ("Echo Trim" if trim else "Delay Line"), 13, Color(Gfx.TEXT, e))
		_mhits["card_keys"] = [[er, "T"]]
	else:
		_mhits["card_keys"] = []
	var btn := Rect2(x - 4, r.end.y - 98, r.size.x - 48, 46)
	var pulse := 0.5 + 0.5 * sin(t * 3.0)
	Ui.glow(ci, btn, 10, Color(Gfx.GOLD, (0.18 + 0.12 * pulse) * e), 14.0)
	Ui.grad_rrect(ci, btn, Color(Ui.ACCENT_HI, e), Color(Gfx.GOLD, e), 10)
	Gfx.text_c(ci, Gfx.heading(), btn.get_center() + Vector2(0, 1), "Start loop %d" % game.loop_no, 18, Color(Ui.ACCENT_INK, e))
	var keys: Array = [["ESC", "Menu"], ["O", "Settings"]]
	if game.loop_no > 1:
		keys.push_front(["BACKSPACE", "Undo"])
	_mhits["card_keys"].append_array(Ui.hint_row(ci, r.position.x, r.end.y - 20, r.size.x, keys, 12, 14.0, e))
	_mhits["card_keys"].append([btn, "ENTER"])
	# the tabs: what the desktop shows as panels beside the map
	var tabs := [["Intel", 3], ["Mastery", 1], ["Loadout", 2]]
	var tx := W - 12.0
	for i in range(tabs.size() - 1, -1, -1):
		var lab: String = tabs[i][0]
		var on := brief_tab == int(tabs[i][1])
		var tw := Gfx.text_w(Gfx.bold(), lab, 14) + 32.0
		var tr := Rect2(tx - tw, H - 56, tw, 44)
		Ui.rrect(ci, tr, Color(Gfx.GOLD, 0.9 * e) if on else Color(Ui.INK_1, 0.88 * e), 10,
			Color(Gfx.GOLD, 0.5 * e) if not on else Color(0, 0, 0, 0), 1)
		Gfx.text_c(ci, Gfx.bold(), tr.get_center(), lab, 14, Color(Ui.ACCENT_INK, e) if on else Color(Gfx.TEXT, e))
		_mhits["card_keys"].append([tr, "TAB%d" % tabs[i][1]])
		tx -= tw + 8.0


## The phone briefing's Intel tab: every intel paragraph, full size, beside the card.
func _brief_intel_compact(card: Rect2, paras: PackedStringArray, e: float) -> void:
	var r := Rect2(card.end.x + 12, 72, W - card.end.x - 24, H - 72 - 66)
	Ui.panel(ci, r, 1, e, Gfx.GOLD)
	var x := r.position.x + 20
	var y := r.position.y + 30
	Ui.eyebrow(ci, Vector2(x, y), "INTEL", Color(Gfx.GOLD, 0.85 * e))
	y += 14
	var iw := r.size.x - 40
	var fs := 14
	while fs > 12 and _paras_h(paras, iw, fs) > r.end.y - 14 - y:
		fs -= 1
	for para in paras:
		var ph := Gfx.font().get_multiline_string_size(para, HORIZONTAL_ALIGNMENT_LEFT, iw, fs).y
		var lines := mini(int((r.end.y - 10 - y) / Gfx.font().get_height(fs)), int(ph / Gfx.font().get_height(fs) + 0.5))
		if lines < 1:
			break
		ci.draw_multiline_string(Gfx.font(), Vector2(x, y + fs), para, HORIZONTAL_ALIGNMENT_LEFT, iw, fs, lines, Color(Gfx.TEXT, e))
		y += ph + Ui.S2


## The height of the briefing's intel paragraphs at font size `fs`, S2 between them.
## The heist's loops as one bar: gold up to this loop (amber-red past par), the par a white tick.
func _loop_bar(bar: Rect2, a := 1.0) -> void:
	var ml: int = game.max_loops()
	Ui.rrect(ci, bar, Color(1, 1, 1, 0.1 * a), bar.size.y / 2.0)
	var px: float = bar.position.x + bar.size.x * game.par() / maxf(ml, 1)
	var fill := bar.size.x * clampf(float(game.loop_no) / maxf(ml, 1), 0.0, 1.0)
	Ui.rrect(ci, Rect2(bar.position, Vector2(minf(fill, px - bar.position.x), bar.size.y)), Color(Gfx.GOLD, a), bar.size.y / 2.0)
	if fill > px - bar.position.x:
		Ui.rrect(ci, Rect2(px, bar.position.y, fill - (px - bar.position.x), bar.size.y), Color(0.95, 0.5, 0.28, a), bar.size.y / 2.0)
	ci.draw_rect(Rect2(px - 1, bar.position.y - 4, 2, bar.size.y + 8), Color(Gfx.TEXT, 0.9 * a))


## The level's goal line in plain words ("Get the $ LOOT out through the green EXIT" -> "Get
## the loot out through an exit"): never colour alone, no all-caps words.
static func _goal_text(g: String) -> String:
	return g.replace("$ LOOT", "loot").replace("the green EXIT", "an exit").replace("EXIT", "exit").replace("LOOT", "loot")


func _paras_h(paras: PackedStringArray, w: float, fs: int) -> float:
	var h := 0.0
	for para in paras:
		h += Gfx.font().get_multiline_string_size(para, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y + Ui.S2
	return h - Ui.S2


func _draw_failed(t: float) -> void:
	if t - game.fx_spotted_at < 0.55 or t < game.fx_card_at:     # (the crew-framing beat first)
		return
	if game.get("results") != null:
		Results.draw_fail(self, t)     # the recap line, advice and map pin (results.gd)
		return
	var a: Actor = game.spotted_actor
	if a == null and game.spotted_by == "police":
		_draw_card(t, "BUSTED", Gfx.DANGER, "The police arrived at %s.\nOnce you take something valuable, you have %d seconds to get the loot out." % [
			game.fmt_time(game.tick), roundi(game.level.police_seconds())],
			_retry_keys())
		return
	var paradox: bool = a != null and a.is_ghost
	var who: String = a.tag if a else "?"
	var by: String = game.spotted_by
	var advice := "Stay out of its sight line, or move while it looks away."
	if by.contains("laser"):
		advice = "Lasers go dark with their breaker, or let a keycard holder through."
	elif by.contains("camera"):
		advice = "Cameras sweep: cross while it looks away, or loop its footage."
	var body := ""
	if paradox:
		body = "Echo %s was spotted by %s at %s.\nEchoes can't dodge: someone changed what it was counting on." % [who, by, game.fmt_time(game.tick)]
	else:
		body = "%s was caught by %s at %s.\n%s" % [Net.label(game, a.player) if a else "Player ?", by, game.fmt_time(game.tick), advice]
	_draw_card(t, "PARADOX" if paradox else "SPOTTED", Gfx.DANGER, body,
		_retry_keys())


## The retry card's keys: undo only when there is a previous loop to undo.
func _retry_keys() -> Array:
	if game.spotted_actor == null and game.modes.bust_is_final():
		return [["ENTER", "The spree is over"], ["ESC", "Menu"]]
	if game.loop_no > 1:
		return [["ENTER", "Retry loop"], ["BACKSPACE", "Undo previous loop"], ["ESC", "Menu"]]
	return [["ENTER", "Retry loop"], ["ESC", "Menu"]]


func _draw_won(t: float) -> void:
	if game.level.rush:
		return     # (its own cheer and result page: rush_ui.gd)
	if t < game.fx_card_at:
		_draw_tally(t)
		return     # the crew's scene: the card waits until it's over (or skipped)
	if game.get("results") != null:
		Results.draw_won(self, t)      # the star goals, best time, "New record!" (results.gd)
		return
	var r := _card_rect(t, 266)
	var a := _card_frame(t, r, Gfx.GOLD)
	var cx := r.get_center().x
	var since: float = t - game.fx_card_at
	Ui.stamp(ci, Vector2(cx, r.position.y + 6), "HEIST COMPLETE", Gfx.GOLD, since - 0.1, 30, -0.04)
	# the same figure as the payout receipt (net, after the fence), not just the bag's face value
	var pay: Dictionary = game.prog.last_payout if game.prog != null else {}
	var amt: int = int(pay.get("p", {}).get("net", 1000 + haul())) if pay.get("result", "") == "won" else 1000 + haul()
	Ui.light(ci, Vector2(cx, r.position.y + 92), Vector2(220, 60), Color(Gfx.GOLD, 0.12 * a))
	# the take counts up, then lands with a squash
	var mc := Vector2(cx, r.position.y + 92)
	Ui.scale_at(ci, mc, 1.0 + 0.14 * Ui.bump(since - 1.15, 0.36))
	Ui.display_c(ci, mc, Progression.money(Ui.count(amt, since, 0.9, 0.25)), 54, Color(Gfx.GOLD, a))
	ci.draw_set_transform(Vector2.ZERO)
	var stars: int = game.last_stars
	var gap := 40.0
	for i in 3:
		var st0 := 1.2 + i * 0.16          # each star lands after the count, one beat apart
		var appear := Ui.ease_out_back(clampf((since - st0) / 0.25, 0.0, 1.0), 2.4)
		if Ui.calm_motion:
			appear = Ui.ease_out((since - st0) / 0.2)
		var p := Vector2(cx + (i - 1) * gap, r.position.y + 146)
		Ui.star_outline(ci, p, 12.0, Color(Gfx.TEXT_DIM, 0.75 * a))
		if i < stars and appear > 0.0:
			if since - st0 > 0.12 and once(["won_star", game.fx_card_at, i]):
				fx.burst(p, 8, Gfx.GOLD, 130.0)
			var ring := clampf((since - st0 - 0.1) / 0.4, 0.0, 1.0)
			if ring > 0.0 and ring < 1.0 and not Ui.calm_motion:
				ci.draw_arc(p, 12.0 + 18.0 * Ui.ease_out(ring), 0, TAU, 28, Color(Gfx.GOLD, 0.6 * (1.0 - ring)), 2.0, true)
			Ui.glow(ci, Rect2(p - Vector2(4, 4), Vector2(8, 8)), 4, Color(Gfx.GOLD, 0.35 * appear), 10.0)
			Gfx.star(ci, p, 12.0 * appear, Gfx.GOLD)
			Gfx.star(ci, p + Vector2(-2.5, -3), 4.0 * appear, Color(1, 0.97, 0.85, 0.55))     # a glint: reads as shiny, not flat
	Gfx.text_c(ci, Gfx.font(), Vector2(cx, r.position.y + 182),
		"Escaped in loop %d  ·  Par %d" % [game.loop_no, game.par()], 13, Color(Gfx.TEXT_DIM.lightened(0.15), a))
	var keys: Array = [["R", "Replay heist"], ["ESC", "Menu"]]
	keys.push_front(["ENTER", "Job board" if game.modes.mode() != Modes.STANDARD else ("Next job" if LevelGen.is_dealt(game.next_job()) else "Next heist")])
	_mhits["card_keys"] = Ui.footer(ci, Rect2(r.position.x, r.end.y - 50, r.size.x, 50), keys, a)


## The win scene's tally (Heist3D._end_scene shakes the loot out of the bag): each piece
## arcs from the crew down into a haul plate that counts up as it lands, with a sparkle and
## a squash. Coins and gems take turns. Same timing on every platform; the sparkles follow
## the particle density.
func _draw_tally(t: float) -> void:
	var bt: float = game.beat_time()
	if bt < 0.0:
		return
	var pay: Dictionary = game.prog.last_payout if game.prog != null else {}
	var total: int = int(pay.get("p", {}).get("net", 1000 + haul())) if pay.get("result", "") == "won" else 1000 + haul()
	var n := Heist3D.WIN_LOOT_N
	var a := clampf((bt - (Heist3D.WIN_LOOT_AT - 0.3)) / 0.25, 0.0, 1.0) * (1.0 - clampf((bt - 3.75) / 0.25, 0.0, 1.0))
	if a <= 0.0:
		return
	var plate := Vector2(W / 2.0, H * 0.8)
	var from := Vector2(W / 2.0, H * 0.42)
	var v = game.local_view()
	if v != null and v.cam != null and game.heist != null:
		var sp: Vector3 = v.to_screen(game.heist.tally_src)     # the bag, over the carrier's head
		if sp.z > 0.0:
			from = Vector2(sp.x, sp.y).clamp(Vector2(40, 60), Vector2(W - 40, H * 0.7))
	var landed := 0
	var fly := 0.42
	for k in n:
		var t0 := Heist3D.WIN_LOOT_AT + Heist3D.WIN_LOOT_STEP * k
		var u := (bt - t0) / fly
		if u >= 1.0:
			landed += 1
			if once(["tally", game.fx_card_at, k]):
				fx.burst(plate + Vector2(0, -6), 5, Color(0.45, 0.95, 1.0) if k % 3 == 2 else Gfx.GOLD, 110.0)
			continue
		if u < 0.0:
			continue
		var side := (float(k % 5) - 2.0) * 34.0
		var p := from.lerp(plate, u) + Vector2(side * sin(u * PI), -110.0 * sin(u * PI))
		var r := 9.0 * (1.0 + 0.3 * sin(u * PI))
		if k % 3 == 2:      # a gem: a little faceted diamond
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.8, -r * 0.2), p + Vector2(0, r),
				p + Vector2(-r * 0.8, -r * 0.2)]), Color(0.45, 0.95, 1.0, a))
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.8, -r * 0.2), p + Vector2(0, -r * 0.1)]),
				Color(0.85, 1.0, 1.0, 0.8 * a))
		else:               # a coin, spinning (its width breathes)
			var w := absf(cos(u * 9.0 + k)) * 0.8 + 0.2
			ci.draw_set_transform(p, 0.0, Vector2(w, 1.0))
			ci.draw_circle(Vector2.ZERO, r, Color(Gfx.GOLD.darkened(0.25), a))
			ci.draw_circle(Vector2.ZERO, r * 0.72, Color(Gfx.GOLD.lightened(0.15), a))
			ci.draw_set_transform(Vector2.ZERO)
	var shown := roundi(float(total) * float(landed) / float(n))
	var last_land := Heist3D.WIN_LOOT_AT + Heist3D.WIN_LOOT_STEP * (landed - 1) + fly
	var squash := 0.1 * Ui.bump(bt - last_land, 0.18) if landed > 0 else 0.0
	var box := Rect2(plate - Vector2(110, 30), Vector2(220, 60))
	Ui.scale_at(ci, plate, 1.0 + squash)
	Ui.rrect(ci, box, Color(0.06, 0.07, 0.1, 0.82 * a), Ui.R_LG, Color(Gfx.GOLD, 0.7 * a), 2.0)
	Ui.eyebrow(ci, box.position + Vector2(16, 20), "Haul", Color(Gfx.GOLD.lightened(0.2), a))
	Ui.display_c(ci, plate + Vector2(24, 4), Progression.money(shown), 30, Color(Gfx.TEXT if landed < n else Gfx.GOLD, a))
	ci.draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- title & settings

## Lobby line for a choice: "PRO  ·  sealed dossier" / "TRAINING  ·  HEIST 1: THE NAME".
func _choice_text(job: int) -> String:
	if job == Rush.JOB:
		return "The Rush  ·  Everyone robs, loop after loop"
	if LevelGen.is_dealt(job):
		var T: Dictionary = LevelGen.tier_info(LevelGen.tier_of(job))
		var lock: String = "" if game.prog.tier_unlocked(LevelGen.tier_of(job)) else ("  ·  Full game" if DemoMode.active() else "  ·  " + game.prog.tier_lock_reason(LevelGen.tier_of(job)))
		return "%s  ·  %s%s" % [T["name"], Ui.cap(String(T["tag"]).to_lower()), lock]
	var nm := String(game.levels[job]["name"])
	return "Training  ·  %s" % (nm.get_slice(". ", 1) if nm.contains(". ") else nm)


## A title-screen card: a difficulty (the job itself stays sealed until the briefing), or
## the next training heist on the first run.
func _job_card(r: Rect2, job: int, sel: bool) -> void:
	var dealt := LevelGen.is_dealt(job)
	var tier := LevelGen.tier_of(job) if dealt else 0
	var T: Dictionary = LevelGen.tier_info(tier) if dealt else {}
	var locked: bool = dealt and not game.prog.tier_unlocked(tier)
	var accent: Color = LevelGen.tier_color(tier) if dealt else Gfx.GOOD
	var k := Ui.glide(["title_card", r.position.x], 1.0 if sel else 0.0, 14.0)
	r = Ui.card(ci, r, k, accent, 1.0, Ui.R_LG, locked)
	var x := r.position.x + 16
	var cw := r.size.x
	var head := String(T["tag"]).to_upper() if dealt else "TRAINING"
	Ui.eyebrow(ci, Vector2(x, r.position.y + 24), head, Color(accent.lightened(0.1), 0.95) if not locked else Color(Gfx.TEXT_DIM, 0.9))
	if dealt:
		Ui.tier_emblem(ci, Vector2(r.end.x - 22, r.position.y + 22), tier, 7.0, Color(accent, 0.45 + 0.55 * k) if not locked
			else Color(Gfx.TEXT_DIM, 0.45))
	else:     # the training card's emblem slot: which of the hand-built heists this is
		var bc := Vector2(r.end.x - 22, r.position.y + 20)
		Ui.rrect(ci, Rect2(bc - Vector2(10, 10), Vector2(20, 20)), Color(accent, 0.16), 6, Color(accent, 0.6), 1)
		Gfx.text_c(ci, Gfx.bold(), bc + Vector2(0, -0.5), str(job + 1), 12, accent.lightened(0.15))
	var title := String(T["name"]) if dealt else String(String(game.levels[job]["name"]).split(". ")[-1]).to_upper()
	var fs := 24
	var fs_min := 15 if cw >= 180.0 else 12      # (a phone's narrow card: a smaller name before an ellipsis)
	while fs > fs_min and Gfx.text_w(Gfx.display(), title, fs) > cw - 32:
		fs -= 1     # long names shrink to fit the card, then clip with an ellipsis
	title = Ui.fit(Gfx.display(), title, fs, cw - 32)
	Ui.display(ci, Vector2(x, r.position.y + 54), title, fs, Color(Gfx.TEXT, 0.6 if locked else 0.78 + 0.22 * k))
	if locked:
		Ui.lock(ci, Vector2(x + 5, r.position.y + 75), 7, Color(Gfx.TEXT_DIM, 0.85))
		ci.draw_string(Gfx.font(), Vector2(x + 16, r.position.y + 79), DemoMode.LOCK_LINE if DemoMode.active() else "Crew rank %d" % T["rank"], HORIZONTAL_ALIGNMENT_LEFT,
			cw - 40, 12, Color(Gfx.TEXT_DIM, 0.95))
		return
	Ui.stars(ci, Vector2(x + 5, r.position.y + 75), game.best_stars(job), 5.5, 14.0)
	# the line beside the stars: the long form, else shorter ones on a narrow card, an ellipsis last
	var crew := String(T["crew_hint"]).replace("-", "–") if dealt else ""
	var subs: Array = ["×%.1f  ·  Crew %s" % [T["mult"], crew], "×%.1f · Crew %s" % [T["mult"], crew], "Crew %s" % crew] if dealt \
		else ["Heist %d of %d" % [job + 1, game.levels.size()], "%d of %d" % [job + 1, game.levels.size()]]
	var sw := cw - 70.0      # (from the stars to 10 px short of the card's edge)
	var sub: String = subs[-1]
	var ssz := 12
	for cand in subs:
		if Gfx.text_w(Gfx.font(), cand, 12) <= sw:
			sub = cand
			break
	if Gfx.text_w(Gfx.font(), sub, 12) > sw:
		ssz = 11
	ci.draw_string(Gfx.font(), Vector2(x + 44, r.position.y + 79), Ui.fit(Gfx.font(), sub, ssz, sw), HORIZONTAL_ALIGNMENT_LEFT, -1, ssz,
		Color(Gfx.TEXT_DIM.lightened(0.08), 1.0))


static var _dbg_hide := PackedStringArray()     # (?stats&hide=...) browser perf probing
var _kick_menu := -1
var _kick_job := -999
var _menu_kick_at := -10.0     # the title menu moved (the wordmark breathes, the row sweeps)
var _job_kick_at := -10.0      # the job cards moved (the new one tilts)


func _draw_title(t: float) -> void:
	if _dbg_hide.is_empty():
		_dbg_hide = PackedStringArray(["-"])
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--web-hide="):
				_dbg_hide = arg.get_slice("=", 1).split(",")
	var full := Rect2(0, 0, W, H)
	var since: float = t - _title_t0()
	var a := Ui.ease_out(since / 0.6)
	# the title's small life comes only after a move (and once on arrival): the wordmark breathes,
	# the row you land on catches an amber sweep, the job card tilts. All of it settles inside the
	# 0.9 s busy window of _title_changing, so the browser's still snapshot can take over again.
	if game.menu_sel != _kick_menu:
		_kick_menu = game.menu_sel
		_menu_kick_at = Gfx.now() if since > 0.3 else -10.0
	if title_sel != _kick_job:
		_kick_job = title_sel
		_job_kick_at = Gfx.now() if since > 0.3 else -10.0
	if not "tbg" in _dbg_hide:
		_title_backdrop(full)
	if Ui.compact:
		_title_compact(t, since, a)
		return
	var oy := floorf((H - Gfx.DESIGN.y) / 2.0)
	ci.draw_set_transform(Vector2(0, oy))    # taller screens: centred
	var L := 64.0
	if "tword" in _dbg_hide:
		pass
	else:
		_title_word(t, a, L)
	if not "tmenu" in _dbg_hide:
		_title_menu(t, since, L, oy)
	if not "tjobs" in _dbg_hide:
		_title_jobs(t, since, a, L, oy)
	if not "tfoot" in _dbg_hide:
		_title_foot(a, L, oy)
	ci.draw_set_transform(Vector2.ZERO)


## A phone's job grid (two columns, right of the menu): the rect of place `i` for `n` cards.
func _job_cell(n: int, i: int) -> Rect2:
	var L := 24.0
	var gap := 8.0
	var gx := L + clampf(W * 0.36, 260.0, 340.0) + 16.0
	var cw := floorf(minf(232.0, (W - gx - L - gap) / 2.0))
	gx = W - L - cw * 2.0 - gap
	var rows_n := ceili(n / 2.0)
	# (a short screen, a browser bar showing: the cards give up height so the last row stays whole)
	var ch := clampf((H - 14.0 - 40.0 - (rows_n - 1) * gap) / maxf(rows_n, 1.0), 80.0, 96.0)
	var gy := maxf(40.0, H - 14.0 - rows_n * (ch + gap) + gap)
	return Rect2(gx + (i % 2) * (cw + gap), gy + (i / 2) * (ch + gap), cw, ch)


## The grid's empty last place (an odd number of cards), in 0..1 of the screen; none: Rect2().
## The crew stands there (scripts/title_scene.gd).
func title_gap(n: int) -> Rect2:
	if n % 2 == 0:
		return Rect2()
	var r := _job_cell(n, n)
	return Rect2(r.position / Vector2(W, H), r.size / Vector2(W, H))


## The title on a phone (Ui.compact, a canvas about 844 x 390): the wordmark and the menu in
## a left column of thumb-sized rows, the job cards in a two-column grid on the right.
## Tapping a row opens it; tapping a card plays it (no key hints: touch says it all).
func _title_compact(t: float, since: float, a: float) -> void:
	var L := 24.0
	var df := Gfx.display()
	var wy := 50.0
	ci.draw_string(df, Vector2(L - 2, wy), "TAKE IT BACK", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(Color.WHITE, a))
	Ui.rrect(ci, Rect2(L, wy + 10, 36, 3), Color(Gfx.GOLD, a), 1.5)
	if DemoMode.active():
		Ui.badge(ci, Vector2(L + Gfx.text_w(df, "TAKE IT BACK", 44) + 50, wy - 16), "FREE DEMO", Gfx.GOLD, 11, 10.0, a)
	# ---- menu: one row per thumb (at least 44 px), the selected row's line under it
	var rows: Array = []
	for i in DemoMode.TITLE_ORDER:
		if not DemoMode.title_hidden(i):
			rows.append(i)
	var y0 := wy + 26.0
	var mw := clampf(W * 0.36, 260.0, 340.0)
	# all rows in one column at 44 px or more; when they don't fit (a short screen, or every row
	# shown off the web), two columns of label-only rows, the selected row's line under them
	var cols := 1 if rows.size() * 44.0 <= H - 14.0 - y0 else 2
	var per := ceili(rows.size() / float(cols))
	var rh := clampf((H - (30.0 if cols == 1 else 44.0) - y0) / per, 44.0, 54.0)
	var cwid := mw if cols == 1 else (mw - 6.0) / 2.0
	var hits: Array = []
	for n in rows.size():
		var i: int = rows[n]
		var sel: bool = i == game.menu_sel
		var k := Ui.glide(["title_menu", i], 1.0 if sel else 0.0, 20.0)
		var row := Rect2(L - 10 + (n / per) * (cwid + 6.0), y0 + (n % per) * rh, cwid, rh - 4)
		if cols == 2:
			k = minf(k, 0.49)      # (label only: the line goes under the columns)
			if sel:
				Ui.rrect(ci, row, Color(Ui.INK_1, 0.6), Ui.R_SM + 2)
				Ui.row_select(ci, row, 1.0)
				var did2 := Ui.scale_at(ci, Vector2(row.position.x + 14, row.get_center().y), Ui.hover_press(["title_menu", i], sel, Gfx.now() - _press_at))
				ci.draw_string(Gfx.heading(), Vector2(row.position.x + 14, row.get_center().y + 7), TITLE_ITEMS[i][0], HORIZONTAL_ALIGNMENT_LEFT,
					row.size.x - 20, 18, Color(Gfx.TEXT, a))
				Ui.unscale(ci, did2)
				ci.draw_string(Gfx.font(), Vector2(L, y0 + per * rh + 14), Ui.fit(Gfx.font(), TITLE_ITEMS[i][1], 12, mw - 20),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM.lightened(0.18), a))
			else:
				ci.draw_string(Gfx.heading(), Vector2(row.position.x + 14, row.get_center().y + 7), TITLE_ITEMS[i][0], HORIZONTAL_ALIGNMENT_LEFT,
					row.size.x - 20, 18, Color(Gfx.TEXT_DIM, 0.9 * a))
			hits.append([row, i])
			continue
		hits.append([row, i])
		if k > 0.01:
			Ui.rrect(ci, row, Color(Ui.INK_1, 0.6 * k), Ui.R_SM + 2)
		Ui.row_select(ci, row, k)
		var ty := row.get_center().y + (0.0 if k < 0.5 else -7.0)
		# the row you land on hops; a tap squishes it (Ui.hover_press: still under Reduce motion)
		var did := Ui.scale_at(ci, Vector2(row.position.x + 16, ty), Ui.hover_press(["title_menu", i], sel, Gfx.now() - _press_at))
		ci.draw_string(Gfx.heading(), Vector2(row.position.x + 16, ty + 7), TITLE_ITEMS[i][0], HORIZONTAL_ALIGNMENT_LEFT,
			-1, 20, Color(Color(Gfx.TEXT_DIM, 0.9).lerp(Gfx.TEXT, k), a))
		Ui.unscale(ci, did)
		if k >= 0.5:
			ci.draw_string(Gfx.font(), Vector2(row.position.x + 16, ty + 24), Ui.fit(Gfx.font(), title_sub(i), 12, row.size.x - 28),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM.lightened(0.18), k * a))
	_mhits["title"] = hits
	# ---- jobs: a two-column grid of cards on the right
	var choices: Array = game.job_choices()
	var n_jobs: int = choices.size()
	var gap := 8.0
	var g0 := _job_cell(n_jobs, 0)
	var cw := g0.size.x
	var ch := g0.size.y
	var gx := g0.position.x
	var gy := g0.position.y
	Ui.eyebrow(ci, Vector2(gx, gy - 10), "LOOP HEISTS", Color(Gfx.TEXT_DIM, a))
	var jh: Array = []
	for i in n_jobs:
		var r := Rect2(gx + (i % 2) * (cw + gap), gy + (i / 2) * (ch + gap), cw, ch)
		jh.append([r, i])
		var jsel := i == posmod(title_sel, n_jobs)
		var tb := Ui.bump(Gfx.now() - _job_kick_at, 0.5) if jsel else 0.0
		var did := Ui.tilt_at(ci, r.get_center() + Vector2(0, 30), -0.03 * tb, 1.0 + 0.02 * tb)     # (Enter: Ui.card squishes it)
		_job_card(r, choices[i], jsel)
		Ui.unscale(ci, did)
	_mhits["jobs"] = jh
	_dim_jobs(Rect2(gx, gy, cw * 2.0 + gap, ceili(n_jobs / 2.0) * (ch + gap) - gap).grow(3))
	_mhits["title_keys"] = []
	if game.title_msg != _title_msg:
		_title_msg = game.title_msg
		_title_msg_at = Gfx.now()
	if _title_msg != "":
		var msg := _title_msg.trim_suffix(".")
		var hold := clampf(4.0 + msg.length() / 25.0, 4.0, 9.0)
		Ui.toast(ci, Vector2(W / 2.0, H - 40), msg, Gfx.GOLD, Gfx.now() - _title_msg_at, hold)


func _title_backdrop(full: Rect2) -> void:
	ci.draw_rect(full, Color(Ui.INK_0, 0.18))
	Ui.hfade(ci, Rect2(0, 0, minf(W * 0.62, 820.0), H), Color(Ui.INK_0, 0.94))
	Ui.hfade(ci, Rect2(0, 0, 560, H), Color(Ui.INK_0, 0.6))     # the menu column stays dark over a bright map
	if Ui.compact and game.title_scene != null and game.title_scene.visible:
		Ui.vfade(ci, Rect2(0, H - 40, W, 40), Color(Ui.INK_0, 0.5), true)     # (a phone: the crew stands in the grid's last place)
	else:
		Ui.vfade(ci, Rect2(0, H - 260, W, 260), Color(Ui.INK_0, 0.9), true)
	Ui.vfade(ci, Rect2(0, 0, W, 120), Color(Ui.INK_0, 0.55))
	Ui.light(ci, Vector2(-60, 40), Vector2(560, 380), Color(Gfx.GOLD, 0.07))


func _title_word(t: float, a: float, L: float) -> void:
	# ---- wordmark, with a faint cold light drifting behind it
	var lp := Vector2(L - 3, 116 + (1.0 - a) * 10.0)
	var drift := sin(t * 0.9) * 2.0
	var df := Gfx.display()
	# the echoes: hollow outlines trailing behind, like the crew's past runs
	Ui.light(ci, lp + Vector2(170 + drift * 6.0, -30), Vector2(300, 90), Color(Gfx.GHOST_TINT, 0.06 * a))
	ci.draw_string(df, lp + Vector2(0, 4), "TAKE IT BACK", HORIZONTAL_ALIGNMENT_LEFT, -1, 86, Color(0, 0, 0, 0.45 * a))
	# the letters breathe: a soft wave rises through them on arrival and after each menu move
	var wt := minf(Gfx.now() - _menu_kick_at, (t - _title_t0()) - 0.45)
	var word := "TAKE IT BACK"
	if wt < 0.0 or wt > 0.85 or Ui.calm_motion:
		ci.draw_string(df, lp, word, HORIZONTAL_ALIGNMENT_LEFT, -1, 86, Color(Color.WHITE, a))
	else:
		for i in word.length():
			var ch := word[i]
			if ch == " ":
				continue
			var e := clampf((wt - i * 0.045) / 0.42, 0.0, 1.0)
			var lift := sin(e * PI)
			var lx := lp.x + Gfx.text_w(df, word.left(i), 86)
			ci.draw_string(df, Vector2(lx, lp.y - 3.0 * lift), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 86,
				Color(Color.WHITE.lerp(Color(1.0, 0.93, 0.78), 0.5 * lift), a))
	Ui.glow(ci, Rect2(L, lp.y + 19, 44, 3), 1.5, Color(Gfx.GOLD, 0.5 * a), 8.0)
	Ui.rrect(ci, Rect2(L, lp.y + 19, 44, 3), Color(Gfx.GOLD, a), 1.5)
	ci.draw_string(Gfx.font(), Vector2(L + 56, lp.y + 25), "Raccoons, loot, and 4 seconds to take back",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(Gfx.TEXT_DIM.lightened(0.15), a))
	if DemoMode.active():
		# the browser demo: a quiet badge by the wordmark, the store link at the foot (demo_end.gd)
		Ui.badge(ci, Vector2(lp.x + Gfx.text_w(df, "TAKE IT BACK", 86) + 62, lp.y - 30), "FREE DEMO", Gfx.GOLD, 11, 12.0, a)


## The title menu's row pitch (online_help.gd puts its F1 hint inside the selected row).
const TITLE_Y := 184.0
const TITLE_RH := 29.0


func _title_menu(t: float, since: float, L: float, oy: float) -> void:
	var row_i := 0
	# ---- menu: one clean list; the selected row says what it does
	var y := TITLE_Y
	var rh := TITLE_RH   # (9 rows: the last one clears the job cards' heading)
	var hits: Array = []
	var guide_w := Ui.key_hint_w("F1", "Guide", 12) + 12.0 if game.menu_sel in [2, 3] else 0.0
	for i in DemoMode.TITLE_ORDER:
		if DemoMode.title_hidden(i):
			continue      # online / quit in the web demo
		var sel: bool = i == game.menu_sel
		var k := Ui.glide(["title_menu", i], 1.0 if sel else 0.0, 20.0)
		var ia := Ui.ease_out((since - 0.08 - row_i * 0.035) / 0.3)
		var row := Rect2(L - 14 - (1.0 - ia) * 12.0, y + row_i * rh, 440, rh - 4)
		hits.append([Rect2(L - 14, y + row_i * rh + oy, 440, rh - 4), i])     # hidden demo rows leave no gap
		row_i += 1
		if k > 0.01:     # a dark plate under the selected row: its text never sits on a bright tile
			Ui.rrect(ci, row, Color(Ui.INK_1, 0.55 * k), Ui.R_SM + 2)
		Ui.row_select(ci, row, k)
		var sw := Gfx.now() - _menu_kick_at
		if sel and sw < 0.6 and not Ui.lite and not Ui.calm_motion:     # a soft amber sweep along the new row
			var se := Ui.ease_out(sw / 0.6)
			Ui.light(ci, Vector2(row.position.x + 30 + (row.size.x - 60) * se, row.get_center().y), Vector2(110, row.size.y * 0.9),
				Color(Gfx.GOLD, 0.26 * sin(se * PI)))
		var label: String = TITLE_ITEMS[i][0]
		# the row you land on gives a little hop; Enter squishes it
		var lp := Vector2(row.position.x + 16 + 4 * k, row.get_center().y)
		var sq := (1.0 + 0.08 * Ui.sel_bump(["title_menu", i], sel)) * (Ui.press_k(Gfx.now() - _press_at) if sel else 1.0)
		Ui.scale_at(ci, lp, sq, Vector2(0, oy))
		ci.draw_string(Gfx.heading(), lp + Vector2(0, 6), label, HORIZONTAL_ALIGNMENT_LEFT,
			-1, 18, Color(Color(Gfx.TEXT_DIM, 0.9).lerp(Gfx.TEXT, k), ia))
		ci.draw_set_transform(Vector2(0, oy))
		if k > 0.02:
			ci.draw_string(Gfx.font(), Vector2(row.position.x + 168, row.get_center().y + 5),
				Ui.fit(Gfx.font(), title_sub(i), 12, row.size.x - 168 - 12 - (guide_w if sel else 0.0)),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM.lightened(0.18), k * ia))
	_mhits["title"] = hits


func _title_jobs(t: float, since: float, a: float, L: float, oy: float) -> void:
	# ---- jobs
	var choices: Array = game.job_choices()
	var n: int = choices.size()
	var gap := 12.0
	var cw := minf(232.0, (W - L * 2.0 - gap * (n - 1)) / n)
	var cy := 478.0
	Ui.eyebrow(ci, Vector2(L, cy - 12), "LOOP HEISTS", Color(Gfx.TEXT_DIM, a))
	Ui.keycap_c(ci, L + Ui.eyebrow_w("LOOP HEISTS") + 12, cy - 12 - 4, GameSettings.inst().menu_glyph("A / D"), 11, 0.85 * a)
	var jh: Array = []
	if game.prog != null and (game.prog.clears as Dictionary).is_empty():
		# a brand-new crew: where to begin, on the cards' own line (beside the A / D key)
		var bx := L + Ui.eyebrow_w("LOOP HEISTS") + 12 + Ui.keycap_w(GameSettings.inst().menu_glyph("A / D"), 11) + 14
		var bs := "START WITH TRAINING"
		Ui.badge(ci, Vector2(bx + Ui.badge_w(bs, 10) / 2.0, cy - 16), bs, Gfx.GOOD, 10, 8.0, a)
	for i in n:
		var job: int = choices[i]
		var sel := i == posmod(title_sel, n)
		var ca := Ui.ease_out((since - 0.25 - i * 0.05) / 0.35)
		var r := Rect2(L + i * (cw + gap), cy + (1.0 - ca) * 16.0, cw, 96)
		jh.append([Rect2(L + i * (cw + gap), cy + oy, cw, 96), i])
		# the card you move to tips up at a corner and settles (a wobble of under 2 degrees)
		var tb := Ui.bump(Gfx.now() - _job_kick_at, 0.5) if sel else 0.0
		var did := Ui.tilt_at(ci, r.get_center() + Vector2(0, 30), -0.03 * tb, 1.0 + 0.02 * tb, Vector2(0, oy))
		_job_card(r, job, sel)
		Ui.unscale(ci, did, Vector2(0, oy))
	_mhits["jobs"] = jh
	_dim_jobs(Rect2(L - 8, cy - 8, W - L * 2.0 + 16, 118))


## The Rush is chosen: these cards belong to the row under it.
func _dim_jobs(r: Rect2) -> void:
	var k := Ui.glide(["title_dim"], 1.0 if game.menu_sel == 8 else 0.0, 14.0)
	if k > 0.01:
		Ui.rrect(ci, r, Color(Ui.INK_1, 0.6 * k), 12)


func _title_foot(a: float, L: float, oy: float) -> void:
	# ---- footer: keys left
	var fy := 622.0
	var kx := L
	var go: String = ["Play", "Open", "Open", "Open", "Open", "Play", "Play", "Quit", "Play"][clampi(game.menu_sel, 0, 8)]
	var fk: Array = []
	for k in [["W / S", "Menu"], ["A / D", "Job"], ["ENTER", go]]:
		var w := Ui.key_hint(ci, Vector2(kx, fy), k[0], k[1], 12, a)
		fk.append([Rect2(kx - 6, fy - 20 + oy, w + 12, 28), k[0]])
		kx += w + 20
	_mhits["title_keys"] = fk
	# a notice ("You left the online game"): a toast over the footer that fades after 4 s
	if game.title_msg != _title_msg:
		_title_msg = game.title_msg
		_title_msg_at = Gfx.now()
	if _title_msg != "":
		var msg := _title_msg.trim_suffix(".")
		var warn := msg.contains("Rank") or msg.contains("save") or msg.contains("Couldn't") or msg.contains("failed")
		warn = warn or msg.contains("host") or msg.contains("connection")
		# long enough to read the what-to-do-next half too (4 s, plus a second per ~25 letters)
		var hold := clampf(4.0 + msg.length() / 25.0, 4.0, 9.0)
		Ui.toast(ci, Vector2(W / 2.0, fy - 40), msg, Gfx.GOLD if warn else Gfx.TEXT_DIM, Gfx.now() - _title_msg_at, hold)
	# (the controls are taught in the first loop: the title stays clean)


func _title_t0() -> float:
	if _title_since < 0.0 or (Gfx.now() - _last_title_draw > 0.5 and Engine.get_process_frames() - _last_title_frame > 3):
		_title_since = Gfx.now()
	_last_title_draw = Gfx.now()
	_last_title_frame = Engine.get_process_frames()
	return _title_since


func _modal_t0(name: String, open: bool) -> float:
	if not open:
		_modal_at.erase(name)
		return 0.0
	if not _modal_at.has(name):
		_modal_at[name] = Gfx.now()
	return _modal_at[name]


func _modal_panel(name: String, r: Rect2, accent: Color) -> float:
	var since := Gfx.now() - _modal_t0(name, true)
	var a := Ui.ease_out(since / Ui.MED)
	Ui.scrim(ci, Rect2(-W, -H, W * 3, H * 3), a)
	var sc := lerpf(0.96, 1.0, a)
	var c := r.get_center()
	ci.draw_set_transform(c - c * sc, 0.0, Vector2(sc, sc))
	Ui.panel(ci, r, 1, a, accent, Ui.R_LG)
	return a
