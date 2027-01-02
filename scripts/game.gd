extends Node2D
## Take It Back: co-op time-loop heist.
##
## Online co-op for 1-4: each player on their own PC, all playing at the same time.
## When the loop ends, the level rewinds and every player's run becomes a ghost that
## replays it exactly. Each loop the crew grows: you + your crew + all your ghosts,
## so heists that need more hands than you have become possible.
## Solo: you team up with your own ghosts.
##
## The simulation is deterministic and runs on recorded input, so online play
## only sends inputs (lockstep, see net.gd).

const PING_TICKS := 150
const FREEZE_TICKS := 40      # "LOOP N" banner + camera swoop before the loop starts
const REWIND_TICKS := 50
const SAVE_PATH := "user://echo_loop_save.cfg"
const TURN_SPEED := 2.6       # keyboard turning (player 2), radians per second
const PAD_LOOK := 3.2
# render layers: who can see what in split screen
const L_SELF := {"A": 2, "B": 4, "C": 32, "D": 64, "E": 512, "F": 1024}       # your own body: hidden from your first-person camera
const L_ARMS := {"A": 8, "B": 16, "C": 128, "D": 256, "E": 2048, "F": 4096}    # your arms + held item: only in your camera
const GHOST_CAP := 12          # ghost bodies at most: max loops = 1 + 12 / crew size
const ALL_LAYERS := 0xFFFFF
const MINIMAP_PX := Vector2(880, 500)   # the planning tablet's map texture (fits any map size)
const MINIMAP_HZ := 12.0

enum State { TITLE, LOBBY, BRIEFING, PLAYING, REWIND, FAILED, WON, OUT_OF_TURNS }

var test_mode := false
var title_map_build := false  # (render only) the level being built is the map behind the title, not a heist
var bot_driven := false       # screenshots: visuals on, input off
var persist_save := true      # false for tests, bots and `-- --no-save`: never write the save file
var levels: Array = []
var level_index := 0              # job id: 0-3 hand-made heists, LevelGen.JOB0 + tier = a dealt job
var deal_solves := true           # host: prove every dealt job with the solver bot (tests may skip it)
var _loading := -1             # the job being built (the curtain's tips)
var curtain: LoadCurtain = null   # see scripts/load_curtain.gd
var peek: MenuPeek = null         # the crew peeking in on the title (scripts/menu_peek.gd)
var dealing := ""                 # shown while the host proves a fresh job (worker thread)
var predeal := Predeal.new()      # host: proves dealt jobs on worker threads, ahead of time (scripts/predeal.gd)
var _deal_wait := {}              # the proof the host is waiting on (a Predeal task), {} if none
var _deal_job := 0
var _deal_then: Callable
var _deal_ctx := {}               # what the wait was started from: a result lands only if it still matches
var _deal_req := 0                # bumps on every wait / cancel (a stale result can't land)
var _pad_lost := false            # offline: the loop paused because a controller was unplugged
var level: Level
var overlay: Node2D
var actor_layer: Node2D
var hud: Hud
var heist: Heist3D
var minimap_vp: SubViewport
var views: Array = []          # PlayerView per seat A-F (only the local one renders)
var sfx: Sfx
var third_person := false
var mouse_sens := 0.0025       # radians per mouse count at sensitivity 1.0
var look_sens := 1.0           # mirrored from settings.gd (user://settings.cfg); client-side only
var invert_y := false
var fov := 72.0                # first person (vertical degrees); third person uses fov - 6
var _need_prev := Vector2i.ZERO   # coop_need() last frame (the short-handed rattle plays once)
var online_ui: Control         # "Play online" (online_rooms.gd): room codes + Direct IP; open while settings_open
var settings_open := false     # the Settings menu (settings_ui.gd) is up over the game
var pause_open := false        # Esc menu (local; online it never pauses the simulation)
var go_count_at := -1.0        # online: the crew's "Starting in 3…" before a briefing's start ends then
var pause_note := ""           # why the game paused by itself (a line under "Paused"), "" for Esc
var focused := true            # the window has focus (offline, the loop choice waits without it)
var _away := false             # online: focus left mid-heist; the pause card greets the return
var pause_sel := 0
var confirm := {}              # an open "are you sure?" prompt: {"title", "body", "yes", "do": Callable}
var state: State = State.BRIEFING:
	set(v):
		if v != state:
			_state_at = Time.get_ticks_msec()
		state = v
var _state_at := 0               # when `state` last changed (ms): a confirm needs a fresh press after it
const CONFIRM_GRACE_MS := 400
var players: Array = ["A"]     # seat letters of the live players, in seat order (lane i = players[i])
var done: Array = []           # per lane: voted "I'm done" (Enter) this loop; part of the simulation
var gone: Array = []           # per lane: disconnected this loop (stands still, no vote)
var crew_lock := 0             # crew size of the current attempt (level.crew_size)
var auto_net := ""             # command line: "host" / "join" (several copies on one PC)
var net: Net
var input_override: Callable   # tests: replaces the keyboard for the local player
var lobby_mode := 0             # host: the game mode picked in the lobby (W / S): Modes.STANDARD..SPREE
var _web_locked := false       # web: the browser granted pointer lock (scripts/demo_mode.gd, docs/WEB_DEMO.md)
var _look_want := false        # web: a click on the game should take the pointer (told to the page: window.echoLook)
var _look_hook := -1           # web: the page asks for the lock inside the click (1), it can't (0), not asked yet (-1)
var _look_off := 0.0           # web: how long mouse look has wanted the pointer without having it (the hint)
var _look_failed := false      # web: the browser refused the lock at least once (the hint says "drag")
var _look_poll := 0.0
var _look_probe := ""          # ?stats: the last window.__echoMouse sent
var _look_hint: Control        # web: "Click to look around" (made on first use)
var design_hud: DesignHud      # the tip cards (their × close rects: touch_controls.gd, the web page's mouse look)
var title_scene: TitleScene     # the crew behind the title (scripts/title_scene.gd)
var menu_sel := 8              # title: 0 solo, 1 hideout, 2 host, 3 join, 4 settings, 5 story, 6 guide, 7 quit, 8 the Rush
const TITLE_ITEMS := 9
var rush_ui: RushUi = null
var rush_pick := ""            # the Rush: the power for the coming loop (tests; else rush_picks)
var rush_match := {}          # guard players: {"order": seats as they guard, "total": seat -> $, "round"} (rush_pvp.gd)
var rush_picks := {}           # the Rush: seat -> the power it drafted for the coming loop
const HideoutBoard := preload("res://scripts/hideout_ui.gd")
var join_ip := "127.0.0.1"
var typing_ip := false
var lobby_msg := ""
var title_msg := ""
var lockpick: Lockpick
var _pending_bits := 0         # CRACK / END to send with the next input
const FP_GADGET_K := 0.42      # a gadget in your first-person mitten (models are ~0.2 m, the view's mittens ~0.08 m)
var gadget_aim := {}           # visual only: {slot, t0} while a thrown / aimed gadget's key is held (Progression)
var deferred_cmds: Array = []
var combo_log: Array = []      # echo combos of this attempt's finished loops, each with its "loop" (scripts/combos.gd)
var caught_log: Array = []     # tags cuffed this loop (tests + end-of-loop recap)  # online commands waiting for this PC to finish the loop
var recordings: Array = []     # {player, loop, frames, path, marks}
# design pass 2 data hooks (scripts/onboarding.gd; the HUD draws them)
var loop_note := ""            # "Loop 1 saved as Echo A1" / "That loop did nothing, so it wasn't kept"
var loop_note_at := -10.0
var idle_loop := false         # the loop that just ended did nothing: the briefing offers undo
var fail_info := {}            # Onboarding.fail_info(): cause, title, advice, culprit pos for "show on map"
var coach_cards: Array = []    # first-time coach cards for this briefing (Onboarding.new_cards)
var _rewind_paths: Array = []  # every body's path of the loop that just ended (the rewind visual)
var loop_no := 1
var lives: Array = []          # live Actors, same order as players
var ghosts: Array = []
var cur: Array = []            # per live player this loop: {frames, path, marks}
var tick := 0
var loop_ticks := 0
var pings: Array = []
var last_event := ""
var feed: Array = []
var show_paths := true
var message := ""              # plain-text summary of the current card (used by tests)
var spotted_actor: Actor
var spotted_by := ""
var last_stars := 0
var freeze_ticks := 0
var _rewind_tick := 0
var _save := ConfigFile.new()
var _minimap_t := 0.0
var _minimap_phase := false
var _dash_cache := {}          # echo tag|path size -> the tablet's dashed path (render only)
var intro: Cinematic          # the story intro while it plays (first launch, or STORY on the title)
var modes := Modes.new()       # game modes: daily / weekly / crime spree / modifiers (scripts/modes.gd)
var online: OnlineHelp        # direct IP (LAN / advanced) helpers and the online guide
var hideout_world: HideoutWorld   # the walkable hideout (scripts/hideout_world.gd), presentation only
var esc_menu: EscMenu         # Esc at the top of the hideout / the online lobby (scripts/esc_menu.gd)
var prog: Progression         # progression hook: wallet, loadout, payout, hideout (scripts/progression.gd)
var guide: Tutorial           # the guided first heist (scripts/tutorial.gd)
var loop_choice: LoopChoice   # between loops: "Rewind replay" or "Start" (scripts/loop_choice.gd)
var results: Results          # star goals, the fail recap, loot pop-ups (scripts/results.gd)
var _intro_quit := false
var fog := Fog.new()           # tablet fog of war: remembered for the attempt (visual only)
var level_seed := 0            # seed of the current attempt (keypad codes, variants): sent with "level"
var guided_labels := false     # assist: explicit floating labels + text prompts (settings, saved)
var keypad_open := false       # local keypad overlay (digits go into the sim as input bits)
var keypad_typed := ""         # what this player has typed on the overlay (display only)
var _digit_queue: Array = []   # one digit per input frame
var tablet_up := false         # local player holds Tab (render; the sim sees the TABLET bit)
var ping_wheel := false        # local: Q held past PING_HOLD shows the ping wheel (render; the sim sees PING + kind)
var ping_aim := Vector2.ZERO   # where the mouse / right stick points on the wheel
var variant_override := {}     # tests: force seeded layout variants (Level.forced_variants)
var _ping_down := -1.0
var emote_wheel := false       # local: T / D-pad left held shows the emote wheel (aimed with ping_aim)
var note_wheel := false        # local: Z / LB held shows the echo-note wheel (scripts/echo_marks.gd; aimed with ping_aim)
var _emote_pending := -1       # a released emote pick waiting for a frame with a free digit field
const PING_HOLD := 0.22        # s: a tap pings "go here", a hold opens the wheel

# visual timestamps
var fx_spotted_at := -10.0
var fx_turn_start := -10.0
var fx_card_at := -10.0


var _web_stats := OS.has_feature("web") and "--web-stats" in OS.get_cmdline_user_args()     # ?stats on the page: draw/triangle counts in the console
var _web_stats_t := 0.0
var _ft := PackedFloat32Array()     # (?stats) this window's frame times, ms: average and 1 % low (phone_check.mjs)
var _ft_at := 0
var _web_hid_ui := false
var _boot_reported := false     # the browser page hides its loading screen on the first frame


var _prof_f0 := 0
var _geo_dumped := false
var _merge_told: Object = null
const TITLE_WEB_ANGLE := 0.75

## Web lite: an idle title holds its last frame. On a built-in GPU the live title drew hundreds
## of separate 2D draws every frame (~40 fps on an Intel UHD). Once nothing on it changes, the
## window's viewport stops drawing (the browser keeps showing the canvas's last frame: a frame
## that draws nothing presents nothing), so an idle title costs no GPU work at all. Any input, a
## window resize, a menu peek or anything changing on the title draws live again at once.
## (It used to show a screenshot of the title instead: get_image() read the frame back from
## the GPU, an 80 ms stall on an Intel UHD every time the mouse stopped.)
var _snap_on := false
var _snap_idle := 0.0
var _snap_hooked := false


func _title_idle_web() -> bool:
	return heist.web_lite and state == State.TITLE and _still_frames > 8 and not settings_open and confirm.is_empty() \
		and intro == null and prog != null and not prog.hideout.visible and not ShaderWarm.busy() \
		and dealing == "" and not (online_ui != null and online_ui.visible) and not hud._title_changing_peek() \
		and not (guide != null and guide.asking) and not (peek != null and peek.showing()) \
		and not (curtain != null and curtain.is_up())     # (the guide question takes the taps before _input: keep it live)


func _web_title_snapshot(delta: float) -> void:
	if not heist.web_lite:
		return
	var idle := _title_idle_web()
	if _snap_on and not idle:
		_snap_off()
	_snap_idle = _snap_idle + delta if idle else 0.0
	if idle and not _snap_on and _snap_idle > 0.5:
		if not _snap_hooked:
			_snap_hooked = true
			get_viewport().size_changed.connect(func(): if _snap_on: _snap_off())
		_snap_on = true
		RenderingServer.viewport_set_update_mode(get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_DISABLED)
		if _web_stats:
			print("[stats] title held")


func _snap_off() -> void:
	_snap_on = false
	_snap_idle = 0.0
	RenderingServer.viewport_set_update_mode(get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_WHEN_VISIBLE)
	hud.title_poke()
var _still_frames := 0
var _still_resets := {}     # (?stats) why the still title re-rendered
var _still_xf := Transform3D()


## Web lite (Heist3D.web_lite): the title camera holds one angle, so once it has settled the 3D
## view stops re-rendering and the menu draws over its last frame. The whole map seen from
## above was the heaviest picture in the game on a built-in GPU (~26 fps on an Intel UHD).
## Anything that changes the picture (window size, settings, leaving the title) re-renders.
## (the frame's heist update) the title's map was held still on the last frame and still may be.
func _title_still_ok() -> bool:
	return heist.web_lite and state == State.TITLE and not bot_driven and not ShaderWarm.busy()


func _title_still() -> bool:
	if not heist.web_lite or state != State.TITLE or bot_driven or ShaderWarm.busy():
		_still_frames = 0     # (a shader warm-up needs the view drawn)
		return false
	var xf := local_view().cam.global_transform
	if xf.origin.distance_to(_still_xf.origin) > 0.01 or xf.basis.z.dot(_still_xf.basis.z) < 0.9999995:
		_still_resets["cam %.3f" % xf.origin.distance_to(_still_xf.origin)] = 1
		_still_xf = xf
		_still_frames = 0
		return false
	_still_frames += 1
	return _still_frames > 8


func _ready() -> void:
	WebBoot.step("engine")
	Ui.lite = Touch.on or (OS.has_feature("web") and "--web-gpu=integrated" in OS.get_cmdline_user_args())     # flatter UI, far fewer draws
	if Touch.on and not test_mode:
		Ui.compact = true     # a phone: the UI canvas is the screen's size (scripts/touch.gd)
		_fit_compact()
		get_viewport().size_changed.connect(_fit_compact)
	get_viewport().size_changed.connect(_check_portrait)
	# The window and taskbar always show the egg icon, also when the project runs through the
	# Godot engine binary (bench/demo runs) rather than the exported exe.
	if DisplayServer.get_name() != "headless":
		var icon := load("res://icon.png") as Texture2D
		if icon != null:
			DisplayServer.set_icon(icon.get_image())
	# crash-safe launch: after a crash, restart once in safe mode (Compatibility, low)
	if not test_mode and not bot_driven and DisplayServer.get_name() != "headless" and not OS.has_feature("web") \
			and not ("--no-save" in OS.get_cmdline_user_args() or "--no-safe-mode" in OS.get_cmdline_user_args()):
		if Gfx.boot(get_tree()):
			set_process(false)
			set_physics_process(false)
			set_process_unhandled_input(false)
			return
	RenderingServer.set_default_clear_color(Gfx.BG)
	get_tree().auto_accept_quit = false     # the window's X goes through quit_game() (_notification)
	_setup_input()
	levels = Levels.all()
	persist_save = not (test_mode or bot_driven or "--no-save" in OS.get_cmdline_user_args())
	RejoinNote.enabled = persist_save      # (a crashed game / reloaded tab gets back into its crew's seat)
	if not test_mode:
		# a damaged save is backed up, then the interrupted write or the last good backup is
		# loaded (SaveIO.load_safe); the player is told on the title
		title_msg = SaveIO.load_safe(_save, SAVE_PATH, persist_save, SaveIO.SAVE_SECTIONS)
		var ip = _save.get_value("settings", "join_ip", "127.0.0.1")
		join_ip = String(ip).left(64) if ip is String else "127.0.0.1"
	var gs := GameSettings.inst()      # settings hook: look, FOV, assists (never the simulation)
	gs.game = self
	if gs.load_msg != "" and not test_mode:
		title_msg = (title_msg + " " + gs.load_msg).strip_edges()
	Input.joy_connection_changed.connect(_on_joy_changed)
	if DisplayServer.get_name() != "headless":
		get_window().min_size = GameSettings.MIN_WINDOW      # the HUD and menus need at least this much room
	gs.changed.connect(_apply_settings)
	gs.changed.connect(func(k): _still_frames = 0; _still_resets["set:" + k] = int(_still_resets.get("set:" + k, 0)) + 1)
	_apply_settings()
	WebBoot.step("settings")
	net = Net.new()
	net.name = "Net"
	net.game = self
	add_child(net)
	net.joined.connect(_on_net_joined)
	net.left.connect(_on_net_left)
	net.failed.connect(_on_net_failed)
	var online_layer := CanvasLayer.new()
	online_layer.layer = 55
	add_child(online_layer)
	online_ui = load("res://scripts/online_rooms.gd").new()
	online_ui.game = self
	online_layer.add_child(online_ui)
	if persist_save and not RejoinNote.read().is_empty():
		get_tree().create_timer(2.0).timeout.connect(rejoin_on_start)     # (after the title is up)
	get_viewport().disable_3d = true     # 3D is drawn through the per-player viewports
	# minimap: the 1024x544 map drawn at the size it is shown, refreshed at MINIMAP_HZ
	minimap_vp = SubViewport.new()
	minimap_vp.size = Vector2i(MINIMAP_PX)
	minimap_vp.transparent_bg = true
	minimap_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	minimap_vp.disable_3d = true
	add_child(minimap_vp)
	heist = Heist3D.new()
	heist.game = self
	add_child(heist)
	title_scene = TitleScene.new()
	title_scene.web_lite = heist.web_lite
	add_child(title_scene)
	for i in Gfx.SEATS.size():
		views.append(_make_view(i))
	WebBoot.step("views")
	if not test_mode:
		sfx = Sfx.new()
		add_child(sfx)
		sfx.music(true)
	WebBoot.step("audio")
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.game = self
	layer.add_child(hud)
	if Touch.on and not test_mode:
		var tc := TouchControls.new()     # a phone or tablet: the on-screen stick and buttons
		tc.game = self
		touch_ui = tc
		var tl := CanvasLayer.new()
		tl.layer = 4
		add_child(tl)
		tl.add_child(tc)
		touch_back = TouchBack.new()      # the corner "‹ Back" over every menu, and the browser's back
		touch_back.game = self
		get_tree().root.add_child.call_deferred(touch_back)     # (last in the tree: its taps come first)
	WebBoot.step("hud")
	if not test_mode:
		var dh := DesignHud.new()     # design pass 2 draw hooks: "?" / "!", sprint ring, stamina, tutorial
		dh.game = self
		layer.add_child(dh)
		design_hud = dh
	rush_ui = RushUi.new()        # the Rush's cards, goal and result (rush_ui.gd)
	rush_ui.game = self
	var rl := CanvasLayer.new()
	rl.layer = 8        # (over the loadout panel)
	add_child(rl)
	rl.add_child(rush_ui)
	prog = Progression.new()      # progression hook
	prog.game = self
	prog.persist = persist_save
	prog.save_path = SAVE_PATH
	prog.load_from(_save)
	modes.game = self
	predeal.game = self
	modes.load_from(_save)
	prog.refresh_trophies(modes, false)     # the Daily / spree trophies need Modes' counters (trophies.gd)
	add_child(prog)
	WebBoot.step("progression")
	online = OnlineHelp.new()     # direct IP: UPnP, invite card, paste, the online guide (scripts/online_help.gd)
	online.game = self
	add_child(online)
	if OS.has_feature("web") and not test_mode:
		_web_first_level()     # (two frames on: the engine's start-up is one long browser task already)
	else:
		load_level(0)
	WebBoot.step("level")
	if DemoMode.active():
		var de: CanvasLayer = load("res://scripts/demo_end.gd").new()
		de.name = "DemoEnd"      # (TouchBack: its Esc is "Keep playing")
		add_child(de)     # the browser demo's end screen + CTA
	if not test_mode:
		curtain = LoadCurtain.new()     # hides the level-load hitch (visual only)
		curtain.rush = func() -> bool: return _loading == Rush.JOB
		add_child(curtain)
		peek = MenuPeek.new()           # the crew peeks in on the title (visual only)
		peek.game = self
		add_child(peek)
	hideout_world = HideoutWorld.new()   # last child: first to see input while you walk the hideout
	hideout_world.game = self
	add_child(hideout_world)
	esc_menu = EscMenu.new()      # Resume / Settings / leave / Exit game where the heist's pause menu isn't
	esc_menu.game = self
	add_child(esc_menu)
	results = Results.new()       # new-player and end-of-loop flow (display only)
	results.game = self
	add_child(results)
	loop_choice = LoopChoice.new()
	loop_choice.game = self
	add_child(loop_choice)
	guide = Tutorial.new()        # (last: its first-launch question sees input first)
	guide.game = self
	add_child(guide)
	WebBoot.step("hideout")
	if not test_mode:
		state = State.TITLE
		_parse_net_args()
		var st: Dictionary = load("res://scripts/web_selftest.gd").requested()
		if not st.is_empty():
			auto_net = "selftest"     # automated checks in a browser tab (docs/WEB_ONLINE.md): no intro
			var node: Node = load("res://scripts/web_selftest.gd").new()
			node.game = self
			node.params = st
			add_child.call_deferred(node)
		# the story intro: once on first launch (never in tests / bots / headless), or `-- intro`
		if "intro" in OS.get_cmdline_user_args():
			play_intro(true)
		elif auto_net == "" and not bot_driven and DisplayServer.get_name() != "headless" and not OS.has_feature("web") \
				and not (_save.get_value("progress", "intro_seen", false) is bool and _save.get_value("progress", "intro_seen", false)):
			play_intro()     # (the browser starts on the title: the film's ~130 materials doubled the first load; Story plays it)


var _boot_prog_ms := 0
var _music_wait_ms := -1


## The browser's first load (docs/WEB_DEMO.md "First load"): the title's shader warm-up's progress
## for the page's start-up bar; the heist music pack mounted when the page has it (WebBoot); and a
## heist's load curtain waits for that pack (at most MUSIC_WAIT_MS, with its progress) when a
## player reaches a heist before it is in, so the heist starts with its music. Render / sound only.
const MUSIC_WAIT_MS := 20000


## Smooth mode's measurement (scripts/settings.gd _smooth_tick): true on a frame of real play (a
## heist being played, or walking the hideout), with no curtain, menu or shader warm-up on screen.
func smooth_sample_ok() -> bool:
	if (curtain != null and curtain.is_up()) or ShaderWarm.busy() or pause_open or bot_driven or intro != null:
		return false
	if esc_menu != null and esc_menu.is_open():
		return false
	if state == State.PLAYING and level != null:
		return true
	return hideout_world != null and hideout_world.walking()


func _web_first_load() -> void:
	var now := Time.get_ticks_msec()
	if not _boot_reported and level != null and now - _boot_prog_ms > 250:
		_boot_prog_ms = now
		WebBoot.progress(ShaderWarm.progress())
	# the music pack goes in behind the start screen or a curtain, or at once in a heist without it
	var mount_ok := not _boot_reported or (curtain != null and curtain.is_up()) \
		or (level != null and state in [State.BRIEFING, State.PLAYING, State.REWIND] and not title_map_build)
	if WebBoot.poll_music(mount_ok) and sfx != null:
		sfx.music_pack_loaded()
	var want := curtain != null and curtain.is_up() and state == State.BRIEFING and level != null and not title_map_build \
		and WebBoot.music_pending()
	if want and _music_wait_ms < 0:
		_music_wait_ms = now
		print("[pack] the heist waits for its music (still downloading)")
	if want and now - _music_wait_ms < MUSIC_WAIT_MS:
		ShaderWarm.hold("music_pack", true)
		var f := WebBoot.music_progress()
		curtain.caption("Downloading the heist music… %d%%" % roundi(100.0 * f) if f >= 0.0 else "Downloading the heist music…")
	elif _music_wait_ms >= 0:
		ShaderWarm.hold("music_pack", false)
		if not want:
			_music_wait_ms = -1


## The browser: the title's map is built two frames after start-up, so its materials' shader
## compiles (several seconds through Direct3D) are not added to the engine's own start-up task.
func _web_first_level() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if level == null:
		var st := state
		title_map_build = true
		load_level(0)     # (it opens the briefing, as in _ready, where the title state is set after it)
		title_map_build = false
		if st == State.TITLE:
			state = State.TITLE
		WebBoot.step("title_map")


func _exit_tree() -> void:
	Gfx.mark_clean_exit()     # (a crash never gets here: see Gfx.boot)
	if not predeal.tasks.is_empty():
		LevelGen.abort_deals()    # quitting / torn down: running background proofs give up (m1)
		for tk in predeal.tasks:
			WorkerThreadPool.wait_for_task_completion(tk["id"])
		predeal.tasks.clear()
		LevelGen.reset_abort()    # (tests build another game in this process)


## Writes the settings / stars save, unless this run must not touch the user's save.
func _write_save() -> void:
	if persist_save:
		SaveIO.save_atomic(_save, SAVE_PATH, true, SaveIO.SAVE_SECTIONS)     # temp file + rename (+ .bak rotation)


## Plays the story cinematic over the title (local only; never during online play).
func play_intro(quit_after := false) -> void:
	if intro != null:
		return
	_intro_quit = quit_after
	_save.set_value("progress", "intro_seen", true)
	_write_save()
	if sfx:
		sfx.music(false)
	Sfx.hush()                    # a phone: the intro's first shots stall; its score fades in once steady (sfx.gd)
	intro = Cinematic.new()
	intro.sfx = sfx
	intro.finished.connect(_on_intro_finished)
	add_child(intro)
	if OS.has_feature("web"):
		intro.web_warm()     # its shaders compile first, a few meshes a frame, under the curtain (scripts/shader_warm.gd)
		if curtain != null:
			curtain.cover("Rolling the film…")


## Local testing: several copies on one PC.
##   godot --path . -- host [--name Ace]          (opens the lobby at once)
##   godot --path . -- join 127.0.0.1 [--name Bo]  (connects at once)
func _parse_net_args() -> void:
	var args := OS.get_cmdline_user_args()
	net.my_name = GameSettings.inst().player_name      # the name typed on the Play online page
	var i := args.find("--name")
	if i >= 0 and i + 1 < args.size():
		net.my_name = args[i + 1]
	if "host" in args:
		auto_net = "host"
		_host()
	elif "join" in args:
		auto_net = "join"
		var j := args.find("join")
		if j + 1 < args.size() and not args[j + 1].begins_with("--"):
			join_ip = args[j + 1]
		typing_ip = false
		state = State.LOBBY
		_join()


func _on_intro_finished(_skipped: bool) -> void:
	intro.queue_free()
	intro = null
	if _intro_quit:
		quit_game()
		return
	if sfx:
		Sfx.hush()                # a phone: the title's first frames stall; its music fades in after (sfx.gd)
		sfx.music(true)


func _make_view(i: int) -> PlayerView:
	var v := PlayerView.new()
	v.index = i
	v.player = Gfx.SEATS[i]
	v.vp = SubViewport.new()
	v.vp.size = Vector2i(1152, 648)
	v.vp.msaa_3d = Viewport.MSAA_4X
	v.vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	v.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	v.vp.use_occlusion_culling = not OS.has_feature("web")     # walls hide what is behind them (Heist3D._build_occluder)
	add_child(v.vp)
	v.cam = Camera3D.new()
	v.cam.fov = fov
	v.cam.near = 0.03
	v.vp.add_child(v.cam)
	v.cam.make_current()
	v.held = Node3D.new()
	v.cam.add_child(v.held)
	v.arms = Node3D.new()
	v.cam.add_child(v.arms)
	return v


## The gameplay actions (p1_*) live in the InputMap, rebindable in Settings > Controls.
func _setup_input() -> void:
	GameSettings.inst().apply_bindings()


## Settings hook: copies the client-side settings the game reads (look, FOV, assists).
func _apply_settings(key := "") -> void:
	var gs := GameSettings.inst()
	look_sens = gs.get_f("mouse_sens")
	invert_y = gs.get_b("mouse_invert")
	fov = GameSettings.vertical_fov(gs.get_f("fov"))
	guided_labels = gs.get_b("guided_labels")
	if key == "" or key == "third_person":
		third_person = gs.get_b("third_person")


## "Play online" (room codes), or straight to its Direct IP page.
func _open_online(direct := false) -> void:
	settings_open = true
	tablet_up = false
	online_ui.open(func() -> void: settings_open = false, 3 if direct else 0)


## Start-up: the game crashed (or the phone tab was reloaded) while seated in a crew whose host
## still holds the seat: go straight back in (Play online's "Getting back into your crew…").
func rejoin_on_start() -> void:
	var note := RejoinNote.read()
	if note.is_empty() or net.active or state != State.TITLE or settings_open:
		return
	settings_open = true
	online_ui.open(func() -> void: settings_open = false, online_ui.Page.QUICK)
	online_ui.rejoin_from_note(note)


func _open_settings() -> void:
	settings_open = true
	tablet_up = false
	GameSettings.inst().open_menu(func() -> void: settings_open = false)


## The Esc menu outside a heist (scripts/esc_menu.gd): "hideout", "hideout_menu" or "lobby".
## Never pauses anything (online the crew goes on).
func open_esc_menu(ctx: String) -> void:
	if esc_menu != null:
		esc_menu.open(ctx)


func esc_menu_open() -> bool:
	return esc_menu != null and esc_menu.is_open()


## Interface sounds (menus): played on the UI bus.
func _play_ui(name: String, db := 0.0, pitch := 1.0) -> void:
	if sfx:
		sfx.play(name, db, pitch, "UI")


# ---------------------------------------------------------------- level / loops

func set_players(n: int) -> void:
	players = Gfx.SEATS.slice(0, clampi(n, 1, Gfx.SEATS.size()))


## The seats that guard this round (none against computer guards).
func rush_cops() -> Array:
	if rush_match.is_empty():
		return []
	return RushPvp.guards(rush_match["order"], rush_match["round"]).filter(func(p): return p in players)


## The Rush: a seat took a card (arg = seat | power number << 3). The loop starts once every
## seat has one. Until then a seat can change its mind.
func _rush_picked(arg: int) -> void:
	var p := arg >> 3
	if not level.rush or state != State.BRIEFING or p < 0 or p >= Rush.POWERS.size() or (arg & 7) >= Gfx.SEATS.size():
		return
	var seat: String = Gfx.SEATS[arg & 7]
	var power: String = Rush.POWERS.keys()[p]
	if not seat in players or seat in rush_cops() or not power in Rush.offer_for(level_seed, loop_no, seat, recordings):
		return
	rush_picks[seat] = power
	_rush_go()


## (A seat held for a player who dropped doesn't keep the crew waiting: it gets its first card.)
func rush_all_picked() -> bool:
	var cops := rush_cops()
	return not rush_picks.is_empty() and players.all(func(p): return rush_picks.has(p) or p in cops \
		or (net.active and int(net.seat_peer[Gfx.SEATS.find(p)]) == -1))


func _rush_go() -> void:
	if level.rush and state == State.BRIEFING and rush_all_picked() and (not net.active or net.is_host):
		net.request.call_deferred("start")      # (the host starts it, for everybody)


func local_view() -> PlayerView:
	return views[net.local_idx]


## Game-flow changes. Online, these arrive from the host and run on both PCs.
func run_cmd(cmd: String, arg: int) -> void:
	go_count_at = -1.0 if cmd != "count" else go_count_at
	match cmd:
		"count":
			# online: the host started the loop from the briefing; it begins in `arg` s (display only)
			go_count_at = Gfx.now() + arg if arg > 0 and state == State.BRIEFING else -1.0
			if arg > 0:
				_play_ui("choice_tick", 0.0, 1.0)
		"level":
			if net.active:
				players = net.occupied()
			level_seed = arg >> 8           # the attempt's seed rides along with the level index
			load_level(arg & 255)
		"start":
			start_turn(arg)
		"seats":
			# the crew changed between loops (someone joined or left); arg = bitmask of seats.
			# The attempt's locked crew size stays: R restarts the heist for the new crew.
			var ps: Array = []
			for s in Gfx.SEATS.size():
				if arg & (1 << s):
					ps.append(Gfx.SEATS[s])
			players = ps
			if state in [State.BRIEFING, State.FAILED, State.WON, State.REWIND] and not (level.rush and state == State.WON):
				_show_briefing()
				_rush_go()
		"mode":
			modes.apply_code(arg)          # host-only: the mode + modifiers of the next "level"
		"undo":
			if level.rush:
				rush_ui.redo()             # (once per run)
			else:
				undo_turn()
		"pick":
			_rush_picked(arg)
		"briefing":
			rush_picks.clear()
			_show_briefing()
		"replay":
			loop_choice.start_replay(arg)   # between loops: the crew watches the last loop again
		_:
			prog.run_cmd(self, cmd, arg)   # progression hook: "loadout", "trim", "delay"


## "level" command argument: job id + the attempt's seed. Hand-made heists (0-3) get a fresh
## seed (restart = new codes). Dealt jobs (LevelGen.JOB0 + tier): asking for the job that is
## loaded, for the same crew, replays the same dealt heist (R, loadout reloads); any other
## ask deals a fresh one (deal_arg). Online only the host builds these (net.gd re-deals
## whatever a client asks for: host_level_arg), so nobody can force a seed.
func level_arg(i: int) -> int:
	if LevelGen.is_dealt(i):
		if i == level_index and level != null and level.def.has("gen") and crew_lock == _crew_now():
			return (i & 255) | (level_seed << 8)
		return deal_arg(i)
	if i == Rush.JOB:      # (the same building again, another draft)
		var b := Rush.building_of(level_seed) if level_index == Rush.JOB else 0
		return i | ((RushPvp.seed_for(b, 0) if level_index == Rush.JOB and RushPvp.on(level_seed) else Rush.seed_for(b)) << 8)      # (always a new match)
	return (i & 255) | ((randi() % 32768) << 8)


## A fresh job of this difficulty: the host picks a seed, the fairness gate proves it (the
## solver bot wins it with this crew in its loop budget) and tunes its clocks. Now and then
## the deal is a landmark: one of the hand-made heists, once training is done.
func deal_arg(job: int) -> int:
	var t := LevelGen.tier_of(job)
	var sd := modes.forced_seed(job)          # daily / weekly / spree: the mode's seed, never a landmark
	var forced := sd >= 0
	if not forced:
		sd = randi() & LevelGen.SEED_MASK
	var lm := -1 if forced else LevelGen.landmark_for(t, sd)
	if lm >= 0 and prog.training_done(self):
		return (lm & 255) | ((randi() % 32768) << 8)
	var full := modes.cached_deal(t, sd, _crew_now()) if forced and deal_solves else -1
	if full < 0:
		full = LevelGen.deal(t, _crew_now(), sd, deal_solves, 8, modes.mods(), 15 if forced else -1, twist_rule(job, forced))   # (a mode's seed: every district)
		if forced and deal_solves:
			modes.cache_deal(t, sd, _crew_now(), full)
	return (job & 255) | (twisted(job, full) << 8)


## A dealt job's heist twist (twists.gd) on top of its full seed: the Daily Job always has
## one, contracts on the harder tiers sometimes. A pure function of the layout seed, so a
## replay of the same job keeps it, and the "level" command carries it to every PC.
## A seed the fairness gate already settled (LevelGen.fair_twist: kept, softened or dropped)
## is passed on as it is.
func twisted(job: int, full: int) -> int:
	if not LevelGen.is_dealt(job) or full < 0 or Twists.decided(full):
		return full
	var sd := modes.forced_seed(job)        # daily / weekly / spree: from the mode's seed (the board can show it ahead)
	return Twists.with_twist(full, Twists.pick(LevelGen.tier_of(job), sd if sd >= 0 else full, modes.mode() == Modes.DAILY))


## The twist rule a deal of this job is proved with (LevelGen.deal_ex "twist"): a mode's job
## keeps the twist its seed shows on the board (the Daily's), a contract picks one from each
## layout seed it tries. Same picks as twisted(), so an unproven deal gets the same twist.
func twist_rule(job: int, forced: bool) -> int:
	if not LevelGen.is_dealt(job):
		return -1
	var sd := modes.forced_seed(job)
	if forced and sd >= 0:
		return Twists.pick(LevelGen.tier_of(job), sd, modes.mode() == Modes.DAILY)
	return LevelGen.TW_PICK


## Host side of a client's "level" request: -1 drops it. A client may restart the loaded job
## or ask for a difficulty; the host deals it (a client's seed is never used) and checks the
## Crew Rank gate on Legend.
func host_level_arg(arg: int, deal := true) -> int:
	var job := arg & 255
	if job == Rush.JOB and arg >= 0:
		if not RushPvp.may_ask(arg >> 8, rush_match):
			return -1
		return job | (RushPvp.redeal(arg >> 8) << 8) if deal else 0
	if job >= LevelGen.JOB0 + LevelGen.TIER_COUNT or arg < 0:
		return -1
	if LevelGen.is_dealt(job) and not prog.tier_unlocked(LevelGen.tier_of(job)):
		return -1
	if job == level_index and (arg >> 8) == level_seed and level != null and crew_lock == _crew_now():
		return arg
	return level_arg(job) if deal else 0


## Host / solo: calls then(arg) with a "level" argument for this job. Proving a fresh dealt
## job (the solver plays it, up to ~15 s on Legend) never runs on the main thread: a job the
## Predeal pre-proved answers at once, otherwise the proof runs on a worker thread behind the
## load curtain (`dealing`, Esc cancels: the proof finishes in the background for next time).
## Everything else (restarts, hand-made heists, tests) answers at once.
## fresh: deal a new job even if this difficulty's job is loaded (after a win).
func with_level_arg(job: int, then: Callable, fresh := false) -> void:
	if modes.forced_job() >= 0:
		job = modes.forced_job()               # daily / weekly / spree: the mode's job, whatever was asked
	var same: bool = job == level_index and level != null and level.def.has("gen") and crew_lock == _crew_now()
	if not LevelGen.is_dealt(job) or (same and not fresh) or test_mode or not deal_solves:
		then.call(deal_arg(job) if fresh and LevelGen.is_dealt(job) else level_arg(job))
		return
	if not _deal_wait.is_empty():
		return       # (one wait at a time)
	var t := LevelGen.tier_of(job)
	var crew := _crew_now()
	var mods: int = modes.mods()
	var sd := modes.forced_seed(job)
	var forced := sd >= 0
	var tk := {}
	if forced:
		if modes.cached_deal(t, sd, crew) >= 0:
			then.call((job & 255) | (twisted(job, modes.cached_deal(t, sd, crew)) << 8))
			return
		tk = predeal.running(t, crew, mods, sd)
		if tk.is_empty():
			tk = predeal.start(t, crew, sd, mods, true)
	else:
		var pre := predeal.take(t, crew, mods)
		if not pre.is_empty():
			sd = int(pre["sd"])
		else:
			tk = predeal.running(t, crew, mods)
			if not tk.is_empty():
				sd = int(tk["sd"])
			else:
				sd = randi() & LevelGen.SEED_MASK
		var lm := LevelGen.landmark_for(t, sd)
		if lm >= 0 and prog.training_done(self):
			then.call((lm & 255) | ((randi() % 32768) << 8))
			return
		if not pre.is_empty() and int(pre["full"]) >= 0:
			then.call((job & 255) | (twisted(job, int(pre["full"])) << 8))      # pre-dealt: instant
			return
		if tk.is_empty():
			tk = predeal.start(t, crew, sd, mods, false)
	dealing = "Casing the building for a %s job" % String(LevelGen.tier_info(t)["name"]).capitalize()
	_deal_wait = tk
	_deal_job = job
	_deal_then = then
	_deal_req += 1
	_deal_ctx = _deal_context()
	confirm = {}                 # the curtain is modal: nothing else stays open under it
	pause_open = false
	if curtain != null:
		curtain.wait(dealing)


## Esc while the host waits on a proof: stop waiting; the proof finishes in the background and
## is kept for the next time this job is asked for.
func cancel_deal() -> void:
	if _deal_wait.is_empty():
		return
	_deal_wait = {}
	_deal_then = Callable()
	_deal_ctx = {}
	_deal_req += 1
	dealing = ""
	if curtain != null:
		curtain.unwait()


## Host: a client's "level" request, checked (host_level_arg) and dealt by the host.
func host_level(arg: int, then: Callable) -> void:
	var job := arg & 255
	if job == Rush.JOB and arg >= 0:
		then.call(job | (RushPvp.redeal(arg >> 8) << 8))      # (they name the building, the draft is the host's)
		return
	if job >= LevelGen.JOB0 + LevelGen.TIER_COUNT or arg < 0:
		return
	if LevelGen.is_dealt(job) and not prog.tier_unlocked(LevelGen.tier_of(job)):
		return
	if job == level_index and (arg >> 8) == level_seed and level != null and crew_lock == _crew_now():
		then.call(arg)
		return
	with_level_arg(job, then)


## Where a deal wait was started from: the game state, the online session and the request.
## A finished proof is handed to its caller only if all of them still match (M2 / M4 in
## docs/playtest/QA_FINDINGS.md); otherwise it is filed for next time (Predeal.store).
func _deal_context() -> Dictionary:
	return {"state": state, "net": net.active, "host": net.is_host, "session": net.session, "crew": _crew_now(), "req": _deal_req}


func _poll_deal() -> void:
	for tk in predeal.poll():
		if not _deal_wait.is_empty() and tk["id"] == _deal_wait["id"]:
			if _deal_context() != _deal_ctx:
				predeal.store(tk)          # the crew moved on (left the lobby, lost the host...): shelve it
				cancel_deal()
				continue
			if not bool(tk.get("proven", true)) and not tk["forced"] and int(tk.get("retries", 0)) < 2:
				# no fair seed was found: deal another one rather than hand over a possibly impossible job
				var again: Dictionary = predeal.start(tk["t"], tk["crew"], randi() & LevelGen.SEED_MASK, tk["mods"], false)
				again["retries"] = int(tk.get("retries", 0)) + 1
				_deal_wait = again
				dealing = "Couldn't find a fair job. Casing another building"
				if curtain != null:
					curtain.wait(dealing)
				continue
			_deal_wait = {}
			_deal_ctx = {}
			dealing = ""
			if tk["forced"]:
				modes.cache_deal(tk["t"], tk["sd"], tk["crew"], tk["full"])
			if not bool(tk.get("proven", true)):
				_push_feed("The fence couldn't prove this job fair. It may be very hard.")
			var then := _deal_then
			_deal_then = Callable()
			then.call((_deal_job & 255) | (twisted(_deal_job, int(tk["full"])) << 8))
			if curtain != null:
				curtain.unwait()       # (a level build covers it first; else it fades off)
		else:
			predeal.store(tk)
	predeal.tick()


func _crew_now() -> int:
	return maxi(net.occupied().size() if net.active else players.size(), 1)


## The level dict of a job: a hand-made heist, or the dealt heist of (tier, seed, crew).
func def_for(job: int, sd: int, crew: int) -> Dictionary:
	if job == 0 and guide != null and guide.active:
		return Tutorial.DEF             # the guide's practice map (tutorial.gd)
	if job == Rush.JOB:
		return Rush.def_for(crew, sd)
	if LevelGen.is_dealt(job) and job >= levels.size():     # (tests append custom maps after the four)
		return LevelGen.generate(LevelGen.tier_of(job), sd, crew)
	return levels[clampi(job, 0, levels.size() - 1)]


## What the crew picks from (title, lobby, briefing): the next training heist while the
## hand-made ones aren't all cleared, then the four difficulties (Legend: Crew Rank 6).
func job_choices() -> Array:
	var out: Array = []
	var tr: int = prog.next_training(self)
	if tr >= 0:
		out.append(tr)
	for t in LevelGen.TIER_COUNT:
		out.append(LevelGen.JOB0 + t)
	return out


## Short label of a job: "HEIST 2" (hand-made) or "PRO JOB" (dealt).
static func job_label(job: int) -> String:
	if job == Rush.JOB:
		return "THE RUSH"
	if LevelGen.is_dealt(job):
		return "%s JOB" % LevelGen.tier_info(LevelGen.tier_of(job))["name"]
	return "HEIST %d" % (job + 1)


## The online lobby's list: the Rush comes last.
func lobby_choices() -> Array:
	return job_choices() + [Rush.JOB]


func choice_job(sel: int) -> int:
	var ch := job_choices() if state != State.LOBBY else lobby_choices()
	return ch[posmod(sel, ch.size())]


## After a win: the next training heist, then a fresh job of the same difficulty.
func next_job() -> int:
	if LevelGen.is_dealt(level_index):
		return level_index
	var tr: int = prog.next_training(self)
	return tr if tr >= 0 else LevelGen.JOB0 + (1 if level_index >= 2 else 0)


func _on_net_joined() -> void:
	online_ui.joined()
	lobby_msg = "" if net.is_host else "Connected! Press %s when you're ready." % GameSettings.inst().menu_glyph("ENTER")


## Everything a player joining between loops needs to rebuild this attempt.
func snapshot() -> PackedByteArray:
	var recs: Array = []
	for r in recordings:
		recs.append({"player": r["player"], "loop": r["loop"], "frames": r["frames"], "path": r["path"], "marks": r["marks"]})
		if level.rush:
			for k in ["power", "earned", "knocks", "took", "loads", "banked"]:
				recs.back()[k] = r[k]
	var d := {"match": rush_match.duplicate(true), "picks": rush_picks.duplicate(), "redo": rush_ui.redo_left, "state": state_name(), "level": level_index, "crew": crew_lock, "seed": level_seed, "loop": loop_no, "players": players,
		"recordings": recs, "gear": level.gear.code if level.gear else 0, "mode": modes.code,   # progression hook: gear; game mode
		"kit": level.gear.kits.duplicate() if level.gear else [0, 0, 0, 0], "residual": level.residual.duplicate(true)}
	var raw := var_to_bytes(d)
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	return out + raw.compress(FileAccess.COMPRESSION_ZSTD)


func apply_snapshot(bytes: PackedByteArray) -> bool:
	var d = parse_snapshot(bytes)
	if d == null:
		return false
	players = d["players"]
	prog.synced_code = int(d.get("gear", 0))   # progression hook
	prog.synced_kit = [0, 0, 0, 0]
	var kit = d.get("kit", [])
	if kit is Array:
		for i in mini(kit.size(), 4):
			prog.synced_kit[i] = int(kit[i]) if (kit[i] is int) else 0
	modes.apply_code(int(d["mode"]) if typeof(d.get("mode")) == TYPE_INT else 0)
	level_seed = int(d.get("seed", 0))
	rush_match = RushPvp.valid_match(d.get("match"))
	load_level(int(d["level"]), int(d["crew"]))
	recordings = d["recordings"]
	if level.rush and not recordings.all(Rush.valid_rec):
		recordings = []
		return false
	if d.get("picks") is Dictionary:
		for p in d["picks"]:
			if p is String and Gfx.SEATS.has(p) and d["picks"][p] is String and Rush.POWERS.has(d["picks"][p]):
				rush_picks[p] = d["picks"][p]
	rush_ui.redo_left = clampi(int(d["redo"]), 0, 1) if typeof(d.get("redo")) == TYPE_INT else 0
	loop_no = int(d["loop"])
	var res = d.get("residual", [])     # Residual Copy items (sim state between loops)
	if res is Array and res.size() <= 4:
		for r in res:
			if r is Array and r.size() == 2 and r[0] is String and Gfx.SEATS.has(r[0]) and String(r[1]) in ["key", "card"]:
				level.residual.append([r[0], String(r[1])])
	_show_briefing()
	match String(d["state"]):
		"LOBBY", "TITLE":
			state = State.LOBBY
		"OUT_OF_TURNS":
			state = State.OUT_OF_TURNS
			message = "OUT OF LOOPS"
	return true


## Decodes and validates a snapshot from the host (null if it is malformed: wrong sizes,
## wrong types, unknown seats). Nothing in it can make this PC crash or loop forever.
static func parse_snapshot(bytes: PackedByteArray) -> Variant:
	if bytes.size() < 5 or bytes.size() > 16 << 20:
		return null
	var n := bytes.decode_u32(0)
	if n == 0 or n > 64 << 20:
		return null
	var raw := bytes.slice(4).decompress(n, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != n:
		return null
	var d = bytes_to_var(raw)       # (never decodes objects)
	if not (d is Dictionary):
		return null
	for k in ["state", "level", "crew", "loop", "players", "recordings"]:
		if not d.has(k):
			return null
	if not (d["players"] is Array) or d["players"].is_empty() or d["players"].size() > Net.MAX_SEATS or not (d["recordings"] is Array) \
			or typeof(d["level"]) != TYPE_INT or typeof(d["crew"]) != TYPE_INT or typeof(d["loop"]) != TYPE_INT \
			or not (d["state"] is String) or d["loop"] < 1 or d["loop"] > 64 or d["crew"] < 0 or d["crew"] > Net.MAX_SEATS:
		return null
	for p in d["players"]:
		if not (p is String) or not Gfx.SEATS.has(p):
			return null
	if d["recordings"].size() > GHOST_CAP + 4:
		return null
	for r in d["recordings"]:
		if not (r is Dictionary) or not (r.get("player") is String) or not Gfx.SEATS.has(r["player"]) \
				or typeof(r.get("loop")) != TYPE_INT or not (r.get("frames") is PackedInt32Array) \
				or not (r.get("path") is PackedVector2Array) or not (r.get("marks") is Array) or r["frames"].size() > 60 * 60 * 10:
			return null
	return d


func _on_net_left(reason: String) -> void:
	net.leave()
	_reset_ui()
	set_players(1)
	title_msg = reason
	state = State.TITLE


## Closes every transient menu, prompt and overlay and stops waiting on a deal: the session
## or the state they belonged to is gone (host lost, kicked, left to the title).
func _reset_ui() -> void:
	cancel_deal()
	confirm = {}
	pause_open = false
	pause_sel = 0
	lockpick = null
	keypad_open = false
	keypad_typed = ""
	tablet_up = false
	ping_wheel = false
	_ping_down = -1.0
	emote_wheel = false
	_emote_pending = -1
	gadget_aim = {}
	_pad_lost = false
	typing_ip = false
	if esc_menu != null:
		esc_menu.close()
	if prog != null:
		if prog.hideout != null:
			prog.hideout.visible = false     # (not close(): that may re-deal the heist)
		if prog.payout_ui != null:
			prog.payout_ui.visible = false
		if prog.gear_hud != null:
			prog.gear_hud.editing = false
	if settings_open:
		var ui = GameSettings.inst().ui
		if ui != null and ui.has_method("close"):
			ui.close()
		settings_open = false
	GameSettings.inst().clear_toggles()


func _on_net_failed(reason: String) -> void:
	if not net.active:
		_reset_ui_keep_join()
		if state not in [State.TITLE, State.LOBBY]:
			set_players(1)          # kicked mid-heist: back to the title with the reason
			title_msg = reason
			state = State.TITLE
			return
	if online_ui.take_failure(reason):
		return     # a room-code join: back to the code box with the reason
	lobby_msg = reason
	if state == State.LOBBY and not net.active:
		typing_ip = true     # back to the address box with the reason, not a "JOINING..." screen that never ends


## _reset_ui for a failed / refused connection: the join screen stays where it is.
func _reset_ui_keep_join() -> void:
	var t := typing_ip
	_reset_ui()
	typing_ip = t


func _host() -> void:
	var err := net.host()
	if err != "":
		title_msg = err
		return
	players = ["A"]
	lobby_msg = ""
	state = State.LOBBY


## What the host tells the crew: the room code, or the IP address(es).
func lobby_invite_text() -> String:
	if net.transport in ["eos", "webrtc"] and online_ui.room != "":
		return "Room code  " + RoomCode.pretty(online_ui.room)
	return "Host IP  " + host_ip_text()


## The host's address(es) to tell the crew.
func host_ip_text() -> String:
	var ips := Net.local_ips()
	return "%s   (port %d)" % [", ".join(ips) if not ips.is_empty() else "127.0.0.1", Net.PORT]


func _join() -> void:
	var addr := OnlineHelp.parse_address(join_ip)     # ip, ip:port, [v6]:port, a hostname or a pasted invite
	if not addr["ok"]:
		lobby_msg = addr["err"]
		return
	join_ip = addr["text"]
	var err := net.join(addr["host"], addr["port"])
	if err != "":
		lobby_msg = err
		return
	_save.set_value("settings", "join_ip", join_ip)
	_write_save()
	online_ui._note_target = join_ip       # (RejoinNote: this address, if the game has to restart)
	lobby_msg = "Connecting to %s..." % join_ip
	typing_ip = false


## Back out of the join screen (or a join in progress) to the title.
func _cancel_join() -> void:
	typing_ip = false
	cancel_deal()
	net.leave()
	set_players(1)
	state = State.TITLE


const IP_CHARS := "0123456789."


## Typing the host's IP with a gamepad: D-pad up / down spins the last character
## through 0-9 and ".", right adds a character, X / left deletes one, A connects, B goes back.
func _pad_ip(b: int) -> void:
	match b:
		JOY_BUTTON_A, JOY_BUTTON_START:
			_join()
		JOY_BUTTON_B:
			_cancel_join()
		JOY_BUTTON_X, JOY_BUTTON_DPAD_LEFT:
			join_ip = join_ip.left(-1)
		JOY_BUTTON_DPAD_RIGHT:
			if join_ip.length() < 40:
				join_ip += "0"
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			if join_ip.is_empty():
				join_ip = "0"
			var i := IP_CHARS.find(join_ip.right(1))
			var d := 1 if b == JOY_BUTTON_DPAD_UP else -1
			join_ip = join_ip.left(-1) + IP_CHARS[posmod(i + d, IP_CHARS.length()) if i >= 0 else 0]
	_play_ui("lever", -14.0, 1.6)


func is_solo() -> bool:
	return players.size() == 1


## At most GHOST_CAP ghosts: 1 + 12 / N loops (4p: 4, 3p: 5, 2p: 7, solo: 13; never more than the level's own limit).
func max_loops() -> int:
	var n := maxi(maxi(crew_lock, players.size()), 1)
	var m := mini(int(level.def["max_loops"]) + prog.extra_loops(self), 1 + GHOST_CAP / n)   # progression hook: Extra Loop Cell
	var gear: Gear = level.gear
	if gear and gear.has_mod(Modes.M_TIGHT):
		m = mini(m, par())                      # One Take: no spare loops
	if gear and gear.has_boon(Modes.B_SPARE):
		m = mini(m + 1, 1 + GHOST_CAP / n)     # spree boon: Spare Loop
	return m


func par() -> int:
	return int(level.def["par_solo"] if is_solo() else level.def["par"])


## Starts an attempt. The crew size is locked here (level.crew_size) unless given.
func load_level(i: int, crew := 0) -> void:
	_still_frames = 0     # a new map behind the title: render it again
	_still_resets["level"] = int(_still_resets.get("level", 0)) + 1
	_loading = i
	if curtain != null:
		curtain.cover()            # (client-side: the build's hitch happens behind it)
		Sfx.hush(true, true)       # a phone: streamed music stays faded until the briefing is up (sfx.gd)
	if prog and level:
		prog.settle(self)          # progression hook: close the previous attempt (bust / walked away)
	level_index = i if i == Rush.JOB else clampi(i, 0, maxi(levels.size(), LevelGen.JOB0 + LevelGen.TIER_COUNT) - 1)
	crew_lock = crew if crew > 0 else players.size()
	rush_picks.clear()
	rush_ui.redo_left = 0
	rush_ui.paid = {}
	ghosts.clear()
	lives.clear()
	if level:
		level.get_parent().remove_child(level)
		level.free()
	level = Level.new()
	level.crew_size = crew_lock
	level.gear = prog.begin_attempt(self)   # progression hook: this attempt's loadout + Heat
	if level_index == Rush.JOB:
		prog.attempt["open"] = false        # (the prototype settles nothing: no payout, rep or Heat)
	level.gear.mode_bits = Modes.sim_bits_of(modes.code)   # game modes: modifiers + spree boons (synced "mode")
	modes.on_attempt()
	minimap_vp.add_child(level)
	level.level_seed = Twists.strip(level_seed)     # (keypad codes, variants: the twist bits stay out)
	level.forced_variants = variant_override
	if level_index != Rush.JOB or not RushPvp.on(level_seed):
		rush_match = {}
	elif rush_match.has("keep"):        # (somebody joins a running match: as the host has it)
		rush_match.erase("keep")
	elif RushPvp.round_of(level_seed) == 0 or rush_match.is_empty():
		rush_match = {"order": RushPvp.order_for(level_seed, players), "total": {}, "round": RushPvp.round_of(level_seed)}
	else:
		rush_match["round"] = RushPvp.round_of(level_seed)
		rush_match.erase("cops")
	var cops: int = rush_match.get_or_add("cops", rush_cops().size()) if not rush_match.is_empty() else 0
	var def := def_for(level_index, level_seed, maxi(1, crew_lock - cops))
	level.load_level(RushPvp.thin_out(def, cops, players.size() - cops) if not rush_match.is_empty() else def)
	fog.range_tiles = Fog.RANGE * (0.5 if level.gear.has_mod(Modes.M_LIGHTS) else 1.0)   # Lights Out: map only up close
	fog.setup(level)
	level.fog = fog
	prog.apply_intel(fog)   # progression hook: bought intel (visual only, this PC's tablet)
	if level.gear.has_boon(Modes.B_INSIDE):
		fog.apply_intel(fog.intel | Fog.I_BLUEPRINT)   # spree boon: Inside Man
	_fit_tablet()
	heist.build(level)
	title_scene.setup(null if level.gear.has_mod(Modes.M_LIGHTS) else level)
	ModesHud.apply_visuals(heist, level.gear.mode_bits)   # Lights Out (render only)
	level.ray_override = heist.sight_ray     # the tablet's cones: cached rays (visual only)
	overlay = Node2D.new()
	level.add_child(overlay)
	overlay.draw.connect(_draw_overlay)
	actor_layer = Node2D.new()
	level.add_child(actor_layer)
	loop_ticks = int(float(level.def["loop_seconds"]) * 60)
	if level.gear and level.gear.crew_has(Gear.C_STRETCH):
		loop_ticks += int(Gear.STRETCH_S * 60.0)     # progression hook: Loop Stretcher
	level.residual = []
	fail_info = {}
	recordings.clear()
	combo_log.clear()
	loop_no = 1
	feed.clear()
	if hud:
		hud.confetti.clear()
	if guide != null:
		guide.on_loaded()
	_show_briefing()


func _prepare_loop() -> void:
	_dash_cache.clear()
	level.reset()
	level.alarm = false
	for c in actor_layer.get_children():
		c.free()
	ghosts.clear()
	lives.clear()
	cur.clear()
	tick = 0
	pings.clear()
	spotted_actor = null
	done.clear()
	gone.clear()
	for rec in recordings:
		var g := _spawn(rec["player"], ghost_tag(rec), true)
		g.frames = rec["frames"]
		g.power = String(rec.get("power", ""))
		g.knocks = (rec.get("knocks", []) as Array).duplicate()
		g.loads = rec.get("loads", [])
		g.banked = (rec.get("banked", []) as Array).duplicate()
		for id in rec.get("took", []):
			level.rush_claims[id] = g.tag
		ghosts.append(g)
	for v in views:
		v.actor = null
	for i in players.size():
		var p: String = players[i]
		var a := _spawn(p, p, false)
		a.facing = Vector2.RIGHT
		if level.rush:
			if p in rush_cops():
				a.cop = true
				a.ice = RushPvp.head_start(level)
				a.position = Rush.cell_at(level) + Vector2(level.TILE * (1 if lives.is_empty() or not lives.any(func(o): return o.cop) else -1), 2 * level.TILE)
				a.prev_position = a.position
		if level.rush and not a.cop:
			a.power = rush_picks.get(p, rush_pick if rush_pick != "" else Rush.offer_for(level_seed, loop_no, p, recordings)[0])
		lives.append(a)
		done.append(false)
		gone.append(false)
		cur.append({"frames": PackedInt32Array(), "path": PackedVector2Array(), "marks": []})
		var v: PlayerView = views[Gfx.SEATS.find(p)]
		v.actor = a
		v.yaw = 0.0
		v.pitch = -0.08
		if guide != null and guide.active and guide.is_guide_level() and not net.active:
			# the guide's first view looks at its first goal (the doorway), not at a wall
			var to := Level.center(Tutorial.C_DOORWAY) - a.position
			if to.length() > 1.0:
				v.yaw = Actor.q_to_yaw(Actor.yaw_to_q(to.angle()))
	prog.prepare_loop(self)       # progression hook: gadget charges left this loop
	heist.rebuild_paths(recordings)
	fog.reveal(ghosts + lives)


## Feed wording (render only): seat letters read as English articles ("A set off the alarm"),
## so a live player is "Player A" and an echo "Echo A1"; "ALARM! ... Police on the way!" is
## written as a plain sentence (the red dot is the cue).
static var _re_echo: RegEx
static var _re_seat: RegEx


## names: online, the name each seat chose ("" = none, feed_names()): a live player is then
## called by name. Only the sim's seat tokens are rewritten (one pass), never a name's letters.
static func _feed_words(text: String, names: Array = []) -> String:
	if _re_echo == null:
		_re_echo = RegEx.create_from_string("(?<![\\w'])(?<!Echo )([A-F])(\\d+)(?![\\w])")     # ("Echo A1" stays as it is)
		_re_seat = RegEx.create_from_string("(?<![\\w'(])(?<!Seat )([A-F])(?=[\\s'!.,:]|$)")
	text = _re_echo.sub(text, "Echo $1$2", true)
	if names.is_empty():
		text = _re_seat.sub(text, "Player $1", true)
	else:
		var out := ""
		var at := 0
		for m in _re_seat.search_all(text):
			var i := "ABCDEF".find(m.get_string(1))
			var nm: String = String(names[i]) if i >= 0 and i < names.size() else ""
			out += text.substr(at, m.get_start() - at) + (nm if nm != "" else "Player " + m.get_string(1))
			at = m.get_end()
		text = out + text.substr(at)
	if text.begins_with("ALARM! "):
		text = "Alarm: " + text.substr(7)
	return text.replace("Police on the way!", "Police are on the way.")


static func ghost_tag(rec: Dictionary) -> String:
	return "%s%d" % [rec["player"], rec["loop"]]


func _spawn(p: String, tag: String, ghost: bool) -> Actor:
	var a := Actor.new()
	a.level = level
	a.player = p
	a.tag = tag
	a.is_ghost = ghost
	a.color = Gfx.PLAYER[p]
	a.position = level.spawns.get(p, level.spawns.get("D", Vector2(48, 48)))      # (seat E or F in a heist: beside D)
	a.prev_position = a.position
	actor_layer.add_child(a)
	return a


func _show_briefing() -> void:
	_prepare_loop()
	coach_cards = Onboarding.new_cards(level.def, prog.coach_seen, prog.my_gadgets(), crew_lock)
	if not coach_cards.is_empty():
		prog.mark_coach(coach_cards)
	state = State.BRIEFING
	Sfx.unhold()                  # (a phone: the music fades back once the briefing runs steady)
	fx_card_at = Gfx.now()
	brief_at = fx_card_at
	message = "%s - loop %d - %d live - %d echo%s" % [level.def["name"], loop_no, lives.size(), ghosts.size(),
		"" if ghosts.size() == 1 else "es"]
	if loop_choice != null:
		loop_choice.on_briefing()     # after a loop: "Rewind replay" or "Start" (3 s countdown)


func start_turn(delay := 0) -> void:
	caught_log.clear()
	if String(confirm.get("yes", "")) == "Undo loop":
		confirm = {}       # (online the crew started meanwhile: that question is moot)
	_prepare_loop()
	if net.active:
		net.begin_loop(delay)
	lockpick = null
	keypad_open = false
	_digit_queue.clear()
	_pending_bits = 0
	state = State.PLAYING
	if not focused and not net.active and not test_mode and not bot_driven and not pause_open:
		open_pause("Paused while the game was in the background.")     # nobody is here to steer
	Sfx.hush()                    # a phone: the first frames of play stall; the heist cue fades in after (sfx.gd)
	last_event = ""
	freeze_ticks = 0 if test_mode else FREEZE_TICKS
	fx_turn_start = Gfx.now()
	for v in views:
		v.cam_xform = local_view().cam_xform


## Backspace in the briefing: undo the last loop. Right after that loop (the "Rewind replay /
## Start" choice is up, or the briefing is under a second old) it asks first ("Undo loop 2?"):
## a key pressed a beat late, meant for the replay's Back, must not throw away the loop just
## recorded. Later on, an experienced player's Backspace undoes at once.
const UNDO_ASK_S := 1.0
var brief_at := -10.0


func request_undo() -> void:
	if loop_no <= 1:
		net.request("undo")
		return
	var fresh: bool = (loop_choice != null and loop_choice.is_open()) or Gfx.now() - brief_at < UNDO_ASK_S
	if not fresh:
		net.request("undo")
		return
	_play_ui("ui_hover")
	ask_confirm("Undo loop %d?" % (loop_no - 1), "The loop you just played and its echo are thrown away.", "Undo loop",
		func() -> void: net.request("undo"))


func undo_turn() -> void:
	idle_loop = false
	if loop_no > 1:
		loop_no -= 1
		recordings = recordings.filter(func(r): return r["loop"] != loop_no)
		combo_log = combo_log.filter(func(c): return int(c["loop"]) != loop_no)
	_show_briefing()


## "Rewind replay" is playing over the briefing (the HUD hides the briefing card meanwhile).
func replay_on() -> bool:
	return loop_choice != null and loop_choice.replaying()


## The "Rewind replay / Start" panel is up (the HUD keeps the Mastery card out from under it).
func loop_choice_up() -> bool:
	return loop_choice != null and loop_choice.mode() == LoopChoice.CHOICE


func is_playing() -> bool:
	return state == State.PLAYING


func state_name() -> String:
	return State.keys()[state]


func rewind_progress() -> float:
	return clampf(float(_rewind_tick) / REWIND_TICKS, 0.0, 1.0)


func best_stars(i: int) -> int:
	return Results.best(self, i)


func fmt_time(ticks: int) -> String:
	var s := ticks / 60
	return "%d:%02d" % [s / 60, s % 60]


func split_active() -> bool:
	return false   # online: every PC shows only its own player, full screen


# ---------------------------------------------------------------- simulation

func _physics_process(_delta: float) -> void:
	if not WebProf.on:
		_physics_body(_delta)
		return
	var t0 := Time.get_ticks_usec()
	_physics_body(_delta)
	WebProf.add("sim", Time.get_ticks_usec() - t0)


func _physics_body(_delta: float) -> void:
	if bot_driven or (test_mode and not net.active):
		return
	while not deferred_cmds.is_empty() and state != State.PLAYING:
		var c: Array = deferred_cmds.pop_front()
		run_cmd(c[0], c[1])
	net.poll()
	if state == State.REWIND:
		_rewind_step()
		return
	if state != State.PLAYING:
		return
	if (pause_open or not confirm.is_empty()) and not net.active:
		return     # offline the Esc menu pauses the loop (online it never does)
	if freeze_ticks > 0:
		freeze_ticks -= 1
		if freeze_ticks == 0:
			fx_turn_start = Gfx.now() - 0.6   # show "GO!" for the rest of the banner
		if freeze_ticks == 30:
			_play("go")
		return
	if not net.active:
		sim_tick([_local_frame()])
		return
	# online lockstep: schedule our input ahead, then simulate every tick whose bundle has arrived
	net.push_local(tick, _local_frame())
	# (a newcomer or a rejoiner fast-forwards through the loop so far: as many ticks as fit in
	# CATCHUP_US this frame, silently, until only a few bundles wait)
	fast_forward = net.backlog() > net.delay + 8
	var t0 := Time.get_ticks_usec()
	var k := 0
	while k < 4 or (fast_forward and Time.get_ticks_usec() - t0 < CATCHUP_US):
		var ins := net.inputs_at(tick)
		if ins.is_empty() or state != State.PLAYING:
			break
		sim_tick(ins)
		k += 1
	fast_forward = false


const CATCHUP_US := 9000           # µs of catch-up simulation a frame (a 60 s loop catches up in a few seconds)
var fast_forward := false          # catching up with a running loop (drop-in / rejoin): no sounds or captions


## A drop-in watcher's copy of the loop ended: wait at a briefing for the host to seat us
## (net.gd: the welcome comes straight after the loop's last bundle).
func _watch_over() -> void:
	_show_briefing()
	message = "Joining the crew…"


## A drop-in watcher's camera follows the crewmate it watches (Tab / click / pad A: the next one).
func _follow_watched() -> void:
	var v := local_view()
	if v.actor != null:
		v.yaw = lerp_angle(v.yaw, v.actor.facing.angle(), 0.2)


func watch_next() -> void:
	if not net.watching or players.is_empty():
		return
	var i := players.find(Gfx.SEATS[net.local_idx])
	net.local_idx = Gfx.SEATS.find(String(players[(i + 1) % players.size()]))
	_play_ui("ui_hover")


## Reconnecting overlay: Esc / pad B / a tap on "Leave" gives up and goes to the title.
func _reconnect_input(event: InputEvent) -> bool:
	# Esc / B / the Leave button ask first ("Leave your crew?"); then Enter / A / Leave leaves,
	# Esc / B / Stay stays. The first 2 s of a drop ignore Esc / B (the key held as the link fell).
	var esc: bool = (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE) \
		or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B)
	var yes: bool = (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]) \
		or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A)
	var tap_leave := false
	var tap_stay := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and hud != null:
		var p: Vector2 = hud.get_global_transform_with_canvas().affine_inverse() * event.position
		tap_leave = NetHud.leave_r.has_point(p)
		tap_stay = NetHud.stay_r.has_point(p)
	var since: int = Net.HOLD_MS - (net.reconnect_until - Time.get_ticks_msec())
	if NetHud.ask_leave:
		if yes or tap_leave:
			NetHud.ask_leave = false
			net.give_up_reconnect("You left the crew. Join again from Play online.")
		elif esc or tap_stay:
			NetHud.ask_leave = false
			_play_ui("ui_back")
	elif tap_leave or (esc and since >= NetHud.ESC_GRACE_MS):
		NetHud.ask_leave = true
		_play_ui("ui_hover")
	return event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton


## Watching (drop-in): Tab, a click or a tap, or pad A / RB looks at the next crewmate.
func _watch_input(event: InputEvent) -> bool:
	var next: bool = (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB) \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_RIGHT_SHOULDER])
	if next:
		watch_next()
	return next


func _local_frame() -> int:
	var v := local_view()
	var f: int = input_override.call(v) if input_override.is_valid() else _read_input(v)
	f |= _pending_bits
	_pending_bits = 0
	if not _digit_queue.is_empty() and not (f & Actor.PING):   # a ping's kind uses the digit field
		f = (f & ~Actor.DIGIT_MASK) | Actor.digit_bits(_digit_queue.pop_front())
	elif _emote_pending >= 0 and not (f & (Actor.PING | Actor.DIGIT_MASK)) and not input_override.is_valid():
		f |= Actor.emote_bits(_emote_pending)    # so does an emote's (it waits for a free tick)
		_emote_pending = -1
	if not input_override.is_valid():
		f = _aim_nudge(v, f)
	return f


## A sim sound's caption words where they depend on who made it ("" = Hud.SOUND_CAPS'): a
## "huh" in the voice of the guard type standing there (Cat, Pup, Drone, Owl, Guard), a
## camera's otherwise.
func sound_words(name: String, p: Vector2) -> String:
	if name == "huh" and level != null:
		var gi := GuardVoice.guard_at(level, p)
		if gi >= 0:
			return GuardVoice.words_for(GuardTypes.type_of(level.guards[gi]), "sus")
		for c in level.cams:
			if (c["pos"] as Vector2).distance_squared_to(p) < 16.0 * 16.0:
				return "Camera: \"Huh?\""
	return ""


# ---- the Laser Pointer's aim distance (Actor.aim) from the camera's pitch: the input carries
# nudges (+-1, +-4 steps a tick, in a free digit field), so every peer and echo sees the same
# value. _aim_sent is what this PC has sent so far; once nothing has been sent for AIM_RESYNC
# ticks (every frame in flight has landed) it takes the sim's own value again.
const AIM_RESYNC := 24
var _aim_sent := 0
var _aim_quiet := 0
var _aim_actor: Actor = null


func _aim_nudge(v: PlayerView, f: int) -> int:
	var a: Actor = v.actor
	if a != _aim_actor:
		_aim_actor = a
		_aim_sent = a.aim if a != null else 0
		_aim_quiet = 0
	if a == null or state != State.PLAYING or a.cuffed or f & (Actor.PING | Actor.EMOTE | Actor.DIGIT_MASK) or not aims(a):
		_aim_quiet += 1
		return f
	if _aim_quiet >= AIM_RESYNC:
		_aim_sent = a.aim
	var d := aim_target(v) - _aim_sent
	var stp := (4 if d >= 4 else -4) if absi(d) >= 4 else signi(d)
	if stp == 0:
		_aim_quiet += 1
		return f
	_aim_sent = clampi(_aim_sent + stp, 0, Actor.AIM_N)
	_aim_quiet = 0
	return f | Actor.aim_bits(stp)


## Does this body's aim matter? (it carries a Laser Pointer: nobody else sends aim nudges)
func aims(a: Actor) -> bool:
	if level == null or level.gear == null or a == null:
		return false
	var s := Gear.seat_of(a.player)
	for k in Gear.SLOTS:
		if level.gear.slot_id(s, k) == "laser_pointer":
			return true
	return false


## The aim step (Actor.aim_for) for where this view's crosshair meets the floor, measured
## along where it looks; level or up: 0 (as far as the dot goes).
func aim_target(v: PlayerView) -> int:
	if v.actor == null or v.cam == null:
		return 0
	var xf: Transform3D = v.cam.global_transform
	var fwd := -xf.basis.z
	if fwd.y > -0.02:
		return 0
	var hit := xf.origin + fwd * (-xf.origin.y / fwd.y)
	var dist := (Vector2(hit.x, hit.z) / Heist3D.S - v.actor.position).dot(Vector2.from_angle(v.yaw))
	return Actor.aim_for(maxf(dist, 0.0))


func _pad_stick(axis_x: JoyAxis, axis_y: JoyAxis) -> Vector2:
	# online-only co-op: every pad on this PC steers the one local player (the stick pushed
	# furthest wins), so a second pad or a pad that reconnects under a new id just works
	var v := Vector2.ZERO
	for p in Input.get_connected_joypads():
		var pv := Vector2(Input.get_joy_axis(p, axis_x), Input.get_joy_axis(p, axis_y))
		if pv.length() > v.length():
			v = pv
	return v if v.length() > _deadzone() else Vector2.ZERO


func _deadzone() -> float:
	return GameSettings.inst().get_f("deadzone") / 100.0


## A phone: the UI canvas follows the window (Touch.compact_size), readable at phone size.
func _fit_compact() -> void:
	var want := Touch.compact_size(get_tree().root.size)
	if get_tree().root.content_scale_size != want:
		get_tree().root.content_scale_size = want


var _portrait := false


## The window changed shape: taller than wide on a touch screen is a phone turned upright.
func _check_portrait() -> void:
	var wsz := get_tree().root.size
	var portrait := wsz.y > wsz.x
	if portrait != _portrait:
		_portrait = portrait
		if portrait and Touch.on:
			_on_portrait()


## A phone turned upright mid-heist: the page covers the game ("Rotate to landscape"), so no
## finger may keep walking. Offline the loop pauses too; online the crew plays on.
func _on_portrait() -> void:
	if touch_ui != null:
		touch_ui._release_all()
	touch_move = Vector2.ZERO
	if state == State.PLAYING and not net.active and not test_mode and not bot_driven and intro == null and not pause_open:
		open_pause("Turn your phone sideways to keep playing.")


## The on-screen move stick on a phone (scripts/touch_controls.gd), -1..1 per axis, y down.
var touch_move := Vector2.ZERO
var touch_ui = null     # TouchControls (a phone or tablet), for Settings > Touch > Edit layout
var touch_back: TouchBack = null     # the corner Back button over menus (a phone or tablet)


func _read_input(v: PlayerView) -> int:
	var yaw_q := Actor.yaw_to_q(v.yaw)
	if v.actor != null and v.actor.cuffed:
		lockpick = null
	if v.actor != null and v.actor.cuffed:
		keypad_open = false
	if pause_open or settings_open or not confirm.is_empty():
		tablet_up = false
		_ping_down = -1.0
		ping_wheel = false
		emote_wheel = false
		return Actor.encode(0, 0, yaw_q, false, false, false)   # Esc menu up (online): stand still
	tablet_up = GameSettings.inst().held("p1_tablet") and not keypad_open and lockpick == null
	if lockpick != null or keypad_open:
		_ping_down = -1.0
		ping_wheel = false
		emote_wheel = false
		GameSettings.inst().use_toggle.reset()     # (tap to toggle: busy hands let go)
		return Actor.encode(0, 0, yaw_q, false, false, false)   # hands busy: stand still
	var fwd := (int(Input.is_action_pressed("p1_up")) - int(Input.is_action_pressed("p1_down"))) * Actor.AXIS
	var strafe := (int(Input.is_action_pressed("p1_right")) - int(Input.is_action_pressed("p1_left"))) * Actor.AXIS
	var stick := _pad_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	if stick != Vector2.ZERO:
		# analog: rescale past the dead zone, then quantise each axis to 4 levels (sim stays deterministic)
		var m := clampf((stick.length() - _deadzone()) / (0.95 - _deadzone()), 0.0, 1.0)
		var s := stick.normalized() * m
		fwd -= roundi(s.y * Actor.AXIS)
		strafe += roundi(s.x * Actor.AXIS)
	if touch_move != Vector2.ZERO:
		# the on-screen stick (scripts/touch_controls.gd): quantised like a pad stick
		var ts := touch_move.limit_length(1.0)
		fwd = clampi(fwd - roundi(ts.y * Actor.AXIS), -Actor.AXIS, Actor.AXIS)
		strafe = clampi(strafe + roundi(ts.x * Actor.AXIS), -Actor.AXIS, Actor.AXIS)
	var use := Input.is_action_just_pressed("p1_use")
	var use_held := Input.is_action_pressed("p1_use")
	if GameSettings.inst().get_i("use_mode") == 1:
		# Settings > Comfort > Hold actions: tap to toggle. A tap on a "(hold)" action keeps Use
		# held until the next tap: the same frames as holding the key (scripts/hold_toggle.gd)
		var can_latch := use and not tablet_up and v.actor != null and bool(level.interact_info(v.actor).get("hold", false))
		var uv: Array = GameSettings.inst().use_input(use_held, can_latch, v.actor == null or v.actor.cuffed)
		use = uv[0]
		use_held = uv[1]
	var prompt := interact_prompt(v) if use and not tablet_up else ""
	if prompt == "crack the safe":
		lockpick = Lockpick.new()      # the safe needs the lock-picking puzzle, not a plain E
		prog.tune_lockpick(lockpick, v.player)   # progression hook: crack tools
		if level_index == 0:
			lockpick.gentle()      # somebody's first safe
		use = false
	elif prompt == "use the keypad":
		keypad_open = true             # digits are typed on the overlay and sent as input bits
		keypad_typed = ""
		use = false
	var sprint := GameSettings.inst().held("p1_sprint")     # key or trigger (InputMap), hold or toggle
	var f := Actor.encode_axes(fwd, strafe, yaw_q, use, Input.is_action_just_pressed("p1_throw"), false, sprint)
	var pk := _ping_input()
	if pk >= 0:
		f |= Actor.ping_bits(pk)
	_emote_input()
	if use_held:
		f |= Actor.USE_HELD
	if tablet_up:
		f |= Actor.TABLET
	return f


## Ping: tap Q / Y = "go here"; hold it to open the wheel, point with the mouse or right
## stick (up: go here, right: danger, left: wait, centre: cancel) and release.
## Returns the kind to send this frame, or -1.
func _ping_input() -> int:
	var now := Gfx.now()
	if Input.is_action_just_pressed("p1_ping") and not emote_wheel:
		_ping_down = now
		ping_aim = Vector2.ZERO
	if _ping_down >= 0.0 and Input.is_action_pressed("p1_ping") and now - _ping_down > PING_HOLD:
		ping_wheel = true
	if _ping_down >= 0.0 and not Input.is_action_pressed("p1_ping"):
		var k := ping_choice() if ping_wheel else Actor.PING_GO
		_ping_down = -1.0
		ping_wheel = false
		return k
	return -1


## Emote wheel: hold T / D-pad left, point with the mouse or right stick at one of eight
## wedges (Cute.WHEEL, clockwise from the top), let go to play it; the centre cancels.
## Render and sound only: the pick rides in the next input frame (Actor.emote_bits).
func _emote_input() -> void:
	if not InputMap.has_action("p1_emote"):
		return
	# (D-pad left is also "Rewind replay" on the loop choice, scripts/loop_choice.gd: that only
	# shows in the briefing, where this never runs; the guard keeps it so)
	if Input.is_action_just_pressed("p1_emote") and not ping_wheel and _ping_down < 0.0 and not loop_choice_up():
		emote_wheel = true
		ping_aim = Vector2.ZERO
	elif emote_wheel and not Input.is_action_pressed("p1_emote"):
		var k := emote_choice()
		emote_wheel = false
		if k >= 0:
			_emote_pending = k


## The emote wheel's current pick: an index into Cute.WHEEL, or -1 (centre: cancel).
func emote_choice() -> int:
	if ping_aim.length() < 22.0:
		return -1
	var a := fposmod(rad_to_deg(ping_aim.angle()) + 90.0, 360.0)   # 0 = up, clockwise
	return int(roundf(a / 45.0)) % Actor.EMOTE_KINDS


## The ping wheel's current pick: Actor.PING_* or -1 (centre: cancel).
func ping_choice() -> int:
	if ping_aim.length() < 22.0:
		return -1
	var a := rad_to_deg(ping_aim.angle())        # 0 = right, -90 = up
	if a > -150.0 and a < -30.0:
		return Actor.PING_GO
	return Actor.PING_DANGER if absf(a) < 90.0 else Actor.PING_WAIT


## Gamepad look for the local player. Runs every frame for smoothness.
func _turn_input(delta: float) -> void:
	if state != State.PLAYING or freeze_ticks > 0 or pause_open or not confirm.is_empty():
		return
	var v := local_view()
	var look := _pad_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	if ping_wheel or emote_wheel or note_wheel:
		if look != Vector2.ZERO:
			ping_aim = look * 80.0      # the right stick points at a wedge instead of looking
		return
	var gs := GameSettings.inst()
	var k := PAD_LOOK * gs.get_f("pad_sens") * delta
	v.yaw = wrapf(v.yaw + look.x * k, -PI, PI)
	v.pitch = _clamp_pitch(v.pitch - look.y * 0.6 * k * (-1.0 if gs.get_b("pad_invert") else 1.0))


## Third person can't look as far up/down (the camera would leave the room), and the
## angle itself is clamped so there is no dead zone when turning back.
func _clamp_pitch(p: float) -> float:
	return clampf(p, -1.1, 0.6) if third_person else clampf(p, -1.35, 1.35)


## Keypad overlay: 0-9 type a digit, Backspace clears, Esc / E closes. Each digit goes
## into the simulation as input bits on the next frames, so ghosts re-type it exactly.
func _keypad_key(k: int) -> void:
	var d := -1
	if k >= KEY_0 and k <= KEY_9:
		d = k - KEY_0
	elif k >= KEY_KP_0 and k <= KEY_KP_9:
		d = k - KEY_KP_0
	if d >= 0:
		_digit_queue.append(d)
		keypad_typed += str(d)
		_play("key_%d" % d, 0.0, 1.0 + 0.03 * keypad_typed.length())     # each digit a step brighter
		var kp := _keypad_near()
		if not kp.is_empty() and keypad_typed.length() >= int(kp["len"]):
			keypad_typed = ""
	elif k == KEY_BACKSPACE:
		_digit_queue.append(Actor.DIGIT_CLEAR)
		keypad_typed = ""
	elif k == KEY_ESCAPE or _keypad_close_action(k):
		keypad_open = false


func _keypad_close_action(k: int) -> bool:
	var e := InputEventKey.new()
	e.physical_keycode = k as Key
	return InputMap.event_is_action(e, "p1_use") or InputMap.event_is_action(e, "p1_tablet")


func _keypad_near() -> Dictionary:
	var a: Actor = local_view().actor
	if a == null:
		return {}
	for kp in level.keypads:
		if a.position.distance_to(Level.center(kp["cell"])) <= 1.4 * Level.TILE:
			return kp
	return {}


func _lockpick_press() -> void:
	if lockpick == null or lockpick.done:
		return
	var r := lockpick.press()
	local_view().use_at = Gfx.now()
	match r:
		"hit": _play("pick_hit", 0.0, 1.0 + lockpick.pin * 0.08)
		"miss": _play("pick_miss")
		"done":
			_play("unlock")
			_pending_bits |= Actor.CRACK


## One fixed 1/60 s step. inputs[i] drives lives[i]. Tests call this directly.
func sim_tick(inputs: Array) -> void:
	if state != State.PLAYING:
		return
	Gfx.sim_frame = Engine.get_process_frames()     # frame pacing (visual only, see Gfx.busy_frame)
	var police0 := level.police_ticks
	level._actors = ghosts + lives
	for g in ghosts:
		if g.down > 0:
			g.prev_position = g.position      # the Rush: on the floor; its recording waits, so it
			g.walking = false                 # goes on from the very same spot
		elif g.cuffed:
			_apply(g, Actor.NEUTRAL)      # frozen; its recording waits for a rescue
		elif level.gear and level.gear.holding(g):
			_apply(g, level.gear.hold_frame(g))   # progression hook: Echo Anchor (its recording waits)
		elif g.frame_i < g.frames.size():
			_apply(g, g.frames[g.frame_i])
			g.frame_i += 1
		else:
			g.prev_position = g.position   # recording finished: stand still
			g.walking = false
	for i in lives.size():
		var f: int = inputs[i] if i < inputs.size() else Actor.NEUTRAL
		if f & Actor.GONE:
			gone[i] = true
			done[i] = false
			f &= ~Actor.GONE
		elif gone[i]:
			gone[i] = false          # its player reconnected (net.gd: the host's resume tick)
		if f & Actor.END:
			done[i] = not done[i]
			f &= ~Actor.END
		if f & Actor.PING and level.gear and level.gear.has_mod(Modes.M_QUIET):
			f &= ~Actor.PING                     # No Talking: pings don't go out (nor into the recording)
			if ((f & Actor.DIGIT_MASK) >> 24) in [11, 12]:
				f &= ~Actor.DIGIT_MASK
		if lives[i].down > 0:      # (not recorded either: an echo nobody knocks down loses no time)
			lives[i].prev_position = lives[i].position
			lives[i].walking = false
			cur[i]["path"].append(lives[i].position)
			continue
		if lives[i].grab_t > 0:      # held by a guard: look, and rewind
			f = (f & (1023 | Actor.CRACK)) | Actor.NEUTRAL
		if lives[i].ice > 0:      # frozen, or a guard holding somebody: look round (and press the freeze ahead)
			f = (f & (1023 | (Actor.THROW if lives[i].cop else 0))) | Actor.NEUTRAL
		if lives[i].bin >= 0:      # in a bin: look around, climb out, or rewind
			f = (f & (1023 | Actor.INTERACT | Actor.CRACK)) | Actor.NEUTRAL
		if lives[i].jailed:      # in the cell: look around, hold E, call for help
			f = (f & (1023 | Actor.USE_HELD | Actor.PING | Actor.EMOTE | (Actor.DIGIT_MASK if f & (Actor.PING | Actor.EMOTE) else 0))) | Actor.NEUTRAL
		if lives[i].cuffed:   # record what really happened: you stood there in cuffs (pings still go out)
			f = (f & (1023 | Actor.PING | (Actor.DIGIT_MASK if f & Actor.PING else 0))) | Actor.NEUTRAL
		cur[i]["frames"].append(f)
		if level.rush:
			lives[i].rec_n = cur[i]["frames"].size()
			Rush.note_load(lives[i])
		_apply(lives[i], f)
		cur[i]["path"].append(lives[i].position)
	var seen := level.step(ghosts + lives)
	_mode_alarms(police0)
	if loop_choice != null:
		loop_choice.track(tick, ghosts, lives)     # (the replay's routes: read only)
	if tick % 6 == 0:
		fog.reveal(ghosts + lives)     # visual only: the tablet's scouted map
	for e in level.take_events():
		if loop_choice != null:
			loop_choice.note(tick, e)
		if level.rush and e.begins_with("Echo combo!"):
			continue                            # (one every few seconds)
		if e.begins_with("Echo combo!"):
			_play("combo_sting")                # its own sting (Sfx._combo_sting: arpeggio, sparkle, echo tail)
			_play("crew_yay", -9.0, 1.18)       # and a little cheer under it
			if hud != null and hud.get("fx") != null:
				hud.fx.fire("combo", e.substr(12).strip_edges().replace("echo Echo ", "Echo "))    # the HUD's combo toast (coop_hud.gd)
		if " got cuffed by " in e:
			caught_log.append(e.get_slice(" ", 0))
			if e.get_slice(" ", 0).length() > 1:
				_play("paradox", -4.0)   # a ghost got caught: your past self needs rescuing
			else:
				_play("cuffs")           # (Sfx adds the egg's "eep!")
		last_event = "[%s] %s" % [fmt_time(tick), e]
		_push_feed(e.replace("echo Echo ", "Echo ").replace("got cuffed by a camera!", "got caught on camera!").replace("got cuffed by a laser!", "tripped a laser!"))
		if hud != null:
			hud.caption_event(e)     # Settings > Comfort > Sound captions (display only)
	# one voice per sound per tick (the nearest): a crew of echoes hitting the same plates and
	# doors on the same tick used to stack the same sample up to a dozen times, very loud.
	# Sfx pans and rolls them off against the local player (presentation only).
	# A guard's (or camera's) "Hm?" is a warning, one per guard: never collapsed, or the kept one
	# could be out of the local player's earshot and they'd get none.
	var nearest := {}
	for snd in level.sounds:
		var d := _dist_to_lives(snd[1])
		var k: String = snd[0] if snd[0] != "huh" else "huh@%v" % [snd[1]]
		if not nearest.has(k) or d < nearest[k][0]:
			nearest[k] = [d, snd[1], snd[0]]
	if sfx and not fast_forward:     # (catching up with a running loop: silent)
		for k in nearest:
			sfx.play_at(nearest[k][2], nearest[k][1])
	if hud != null and not fast_forward:     # Settings > Sound captions (display only; shown even when muted)
		for k in nearest:
			var name: String = nearest[k][2]
			var sp: Vector2 = nearest[k][1]
			if sfx != null and not sfx.audible(name, sp):
				continue      # out of earshot: no sound, no caption
			hud.sound_caption(name, sp, sound_words(name, sp))
	level.sounds.clear()
	tick += 1
	pings = pings.filter(func(p): return p["until"] > tick)
	if net.active or net.record_hashes:
		net.check(tick, world_hash())
	if net.watching and (not seen.is_empty() or level.loot_escaped() or tick >= loop_ticks or vote_passed()):
		_watch_over()     # a drop-in watcher: this loop isn't theirs (no results, no payout)
		return
	if not seen.is_empty():
		_fail(seen)
	elif level.loot_escaped():
		_win()
	elif tick >= loop_ticks or vote_passed() or (level.rush and Rush.lost(lives, gone)):
		level.called_off = level.rush and vote_passed() and not Rush.lost(lives, gone)
		_end_loop()


## Glass Cannon / Ghost: a cuff (or, Ghost, any alarm but lifting the loot) is a bust: the
## police are already outside. Pure sim state, so every PC agrees.
func _mode_alarms(police0: int) -> void:
	var gear: Gear = level.gear
	if gear == null or level.police_ticks == 0:
		return
	var bust := gear.bust_now
	if gear.has_mod(Modes.M_GHOST) and police0 < 0 and level.police_ticks > 0 and not level.theft_alarm:
		bust = true
	if bust:
		gear.bust_now = false
		level.police_ticks = 1
		level.events.append("No second chances: the police are already here!")


## Who votes on ending the loop: connected, un-cuffed live players (if everyone is
## cuffed, the cuffed ones vote). Returns lane indices.
func voters() -> Array:
	var out: Array = []
	for i in lives.size():
		if not gone[i] and not lives[i].cuffed:
			out.append(i)
	if out.is_empty():
		for i in lives.size():
			if not gone[i]:
				out.append(i)
	return out


func votes_done() -> int:
	var n := 0
	for i in voters():
		if done[i]:
			n += 1
	return n


## The loop ends early once every voter has pressed Enter ("I'm done").
func vote_passed() -> bool:
	var v := voters()
	return not v.is_empty() and votes_done() == v.size()


## Checksum of everything that matters, to detect online desyncs.
func world_hash() -> int:
	var h := tick
	for a in ghosts + lives:
		h = (h * 31 + int(a.position.x * 8.0)) % 1000000007
		h = (h * 31 + int(a.position.y * 8.0)) % 1000000007
	for it in level.items:
		h = (h * 31 + int(it["pos"].x) + int(it["gone"]) * 7) % 1000000007
	for i in done.size():
		h = (h * 31 + int(done[i]) + int(gone[i]) * 2) % 1000000007
	return level.hash_into(h)


func _dist_to_lives(p: Vector2) -> float:
	var d := 1e9
	for a in lives:
		d = minf(d, a.position.distance_to(p) / 32.0)
	return d


func _play(name: String, db := 0.0, pitch := 1.0) -> void:
	if sfx:
		sfx.play(name, db, pitch)
	if hud != null and state == State.PLAYING:
		hud.sound_caption(name)


## Online: the name each seat chose ("" for none) for _feed_words; offline [] (today's
## "Player B"). Presentation only: the sim's events never carry a name.
func feed_names() -> Array:
	if net == null or not net.active:
		return ["You"] if level != null and level.rush else []
	var rush: bool = level != null and level.rush
	return range(Net.MAX_SEATS).map(func(s): return "You" if rush and s == net.local_idx else net.name_of(s))


## A sim event line for the feed (it starts with the seat or echo tag that did it: "B grabbed…").
func _push_feed(text: String) -> void:
	var col: Color = Gfx.TEXT
	if text.length() > 0 and text[0] in Gfx.SEATS and (text.length() == 1 or not text[1].to_upper() in "ABCDEFGHIJKLMNOPQRSTUVWXYZ"):
		col = Gfx.PLAYER[text[0]]          # the seat token, not a word ("All…") or a name
	text = _feed_words(text, feed_names()).replace("echo Echo ", "Echo ").replace(" You", " you")
	text = text.replace("[use]", GameSettings.inst().hint("p1_use"))     # the sim's text names no key (after the seats: a key may be E or F)
	if text.begins_with("Alarm: Grab") and rush_ui.guard():
		text = "Alarm: Thieves in the building"
	if text.begins_with("Alarm:"):
		# one alarm line per alarm (a theft, a camera and a cuffing can all call it)
		for e in feed:
			if String(e["text"]).begins_with("Alarm:") and Gfx.now() - float(e["time"]) < 6.0:
				return
		col = Gfx.DANGER
	feed.push_front({"text": text, "time": Gfx.now(), "color": col})
	if feed.size() > 4:
		feed.pop_back()


## A finished line for the feed (net.gd: joins, leaves, desyncs), coloured by `seat` (-1 none):
## never re-worded, so a name like "Big D" stays as typed.
func push_feed_line(text: String, seat := -1) -> void:
	var col: Color = Gfx.PLAYER[Gfx.SEATS[seat]] if seat >= 0 and seat < Gfx.SEATS.size() else Gfx.TEXT
	feed.push_front({"text": text, "time": Gfx.now(), "color": col})
	if feed.size() > 4:
		feed.pop_back()


func _apply(a: Actor, f: int) -> void:
	a.apply_move(f)
	if f & (Actor.INTERACT | Actor.THROW) and not a.is_ghost:
		for v in views:
			if v.actor == a:
				v.use_at = Gfx.now()    # visual only: the first-person hand reaches out
				if f & Actor.THROW and a.held != null:
					v.throw_at = v.use_at
					v.throw_kind = a.held["kind"]
	var did := ""
	if f & Actor.INTERACT:
		did = level.interact(a)
	if f & Actor.CRACK:      # (the Rush has no lock puzzle: there it is the rewind)
		did = level.crack(a) if not level.rush else Rush.rewind(level, a)
	var digit := Actor.digit_of(f)
	if digit >= 0:
		var k := level.keypad_input(a, digit)
		if k != "":
			did = k
	if f & Actor.THROW:
		var t := level.throw(a)
		if t != "":
			did = t
	if f & Actor.PING and not RushPvp.hidden(local_view().actor, a, true):      # (the other side's pings are theirs)
		var pk := Actor.ping_kind(f)
		_play("ping", 0.0 if not a.is_ghost else -6.0, [1.0, 0.75, 1.2][pk])
		pings.append({"pos": a.position, "tag": a.tag, "until": tick + PING_TICKS, "color": a.color, "kind": pk,
			"ghost": a.is_ghost})
		did = ("ping: " + Actor.PING_NAMES[pk]) if did == "" else did
	if f & Actor.EMOTE:
		_on_emote(a, Actor.emote_of(f))           # render and sound only: nothing in the sim
	if f & Gear.BITS:
		did = prog.use_gadgets(self, a, f, did)   # progression hook: gadgets (gadgets.gd)
	var i := lives.find(a)
	if did != "" and i >= 0:
		cur[i]["marks"].append({"tick": tick, "pos": a.position, "text": did})


## An emote-wheel pick (live crew or an echo replaying one): the figure plays it, with a
## little sound at its spot. Never touches sim state.
## Each emote: its piano gesture (sfx/emote_<kind>, tools/audio/emote_sfx.py, on the score's
## recorded piano) and, for some, a quiet crew voice or a soft impact under it.
const EMOTE_SFX := {"party": ["crew_yay", -4.0, 1.05], "twirl": ["", 0.0, 1.0], "flex": ["crew_huff", -5.0, 0.9],
	"slide": ["", 0.0, 1.0], "faint": ["crew_oops", -4.0, 0.85], "roll": ["", 0.0, 1.0],
	"sideeye": ["crew_hmm", -5.0, 1.0], "bonk": ["clunk", -12.0, 1.6]}
func _on_emote(a: Actor, k: int) -> void:
	if k < 0 or k >= Cute.WHEEL.size():
		return
	var kind: String = Cute.WHEEL[k][0]
	var s: Array = EMOTE_SFX[kind]
	if sfx:
		var quiet := 6.0 if a.is_ghost else 0.0
		sfx.play_at("emote_" + kind, a.position, -quiet)
		if String(s[0]) != "":
			sfx.play_at(String(s[0]), a.position, float(s[1]) - quiet, float(s[2]))
	if heist:
		heist.emote(a, kind)
	for v in views:          # first person: your own emote shows on your mitts
		if v.actor == a:
			v.emote_left = float(Cute.EMOTES.get(kind, 0.0))     # (the camera steps out to show it: _auto_tp)
		if v.actor == a and _fp_fx.has(v):
			_fp_fx[v]["em"] = kind
			_fp_fx[v]["em_t"] = Gfx.now()


func _fail(seen: Dictionary) -> void:
	_bank_combos()
	state = State.FAILED
	lockpick = null
	keypad_open = false
	spotted_actor = seen["actor"]
	spotted_by = seen["by"]
	level.alarm = true
	fx_spotted_at = Gfx.now()
	fx_card_at = fx_spotted_at + 0.55 + _crew_beat(true)
	fail_info = Onboarding.fail_info(level.last_catch)
	if spotted_actor == null:
		_play("siren")
		message = "BUSTED! The police arrived at %s." % fmt_time(tick)
		prog.on_result(self, "busted")   # progression hook
		return
	spotted_actor.alert = true
	_play("paradox" if spotted_actor.is_ghost else "alarm")
	if level.last_catch.has("held_out"):     # co-op: held in cuffs and nobody came in time
		message = ("CAUGHT! Nobody freed %s in time (%s)." if String(level.last_catch["held_out"]) == "time"
			else "CAUGHT! The whole crew is in cuffs (%s).") % ([Net.label(self, spotted_actor.player), fmt_time(tick)]
			if String(level.last_catch["held_out"]) == "time" else [fmt_time(tick)])
	elif spotted_actor.is_ghost:
		message = "PARADOX! Echo %s was spotted by %s at %s." % [spotted_actor.tag, spotted_by, fmt_time(tick)]
	else:
		message = "SPOTTED! %s was caught by %s at %s." % [Net.label(self, spotted_actor.player), spotted_by, fmt_time(tick)]


func _end_loop() -> void:
	_bank_combos()
	lockpick = null
	keypad_open = false
	if loop_choice != null:
		loop_choice.loop_ended()      # keep this loop for "Rewind replay" (display only)
	_rewind_paths = []
	for r in recordings:
		_rewind_paths.append(r["path"])
	# Idle loops (design pass 2): every body is still recorded (echo order and the lockstep
	# stay exactly as before), but a loop where nobody did anything (no action, never left
	# the spawn) is flagged so the briefing offers to undo it instead of silently burning it.
	var saved: Array = []
	var idle := true
	for i in lives.size():
		_rewind_paths.append(cur[i]["path"])
		recordings.append({"player": players[i], "loop": loop_no, "frames": cur[i]["frames"],
			"path": cur[i]["path"], "marks": cur[i]["marks"]})
		if level.rush:
			recordings.back()["power"] = lives[i].power
			recordings.back()["knocks"] = lives[i].knocks
			recordings.back()["took"] = lives[i].took
			recordings.back()["loads"] = lives[i].loads
			recordings.back()["banked"] = lives[i].banked
			recordings.back()["earned"] = int(level.rush_by.get(lives[i].tag, 0))
		saved.append("Echo %s" % ghost_tag(recordings.back()))
		if not Onboarding.is_idle(cur[i]["frames"], cur[i]["path"]):
			idle = false
	rush_picks.clear()
	# Residual Copy: a key or keycard in a live player's hands reappears at their spawn
	level.residual = []
	for i in lives.size():
		var h = lives[i].held
		if h != null and String(h["kind"]) in ["key", "card"]:
			level.residual.append([players[i], String(h["kind"])])
	loop_note_at = Gfx.now()
	idle_loop = idle
	if idle:
		loop_note = "Loop %d did nothing. Press %s in the briefing to undo it." % [loop_no, "Backspace"]
	else:
		loop_note = "Loop %d saved as %s" % [loop_no, ", ".join(PackedStringArray(saved))]
	_push_feed(loop_note)
	if loop_no >= max_loops() or recordings.size() > GHOST_CAP:   # next loop would exceed the ghost cap
		state = State.OUT_OF_TURNS
		fx_card_at = Gfx.now()
		message = "OUT OF LOOPS"
		fail_info = Onboarding.fail_info({}, "OUT_OF_TURNS")
		if level.rush:
			RushPvp.bank(self)
			rush_ui.settle(false)
		return
	loop_no += 1
	if test_mode:
		_show_briefing()
	else:
		state = State.REWIND
		_rewind_tick = 0
		_play("rewind")
		Sfx.hush(true, true)   # a phone: the loop's end and the rewind stall: music stays down until the next briefing (sfx.gd)
		if hud != null:
			hud.sound_caption("rewind")


## Visual only: everyone runs backwards along their path, then the next briefing.
func _rewind_step() -> void:
	_rewind_tick += 1
	var k := rewind_progress()
	var e := k * k * (3.0 - 2.0 * k)
	var all: Array = ghosts + lives
	for i in mini(all.size(), _rewind_paths.size()):
		var p: PackedVector2Array = _rewind_paths[i]
		if p.is_empty():
			continue
		var idx := int((1.0 - e) * (p.size() - 1))
		all[i].prev_position = all[i].position
		all[i].position = p[idx]
		all[i].walking = true
		all[i].mark_walking()
	if _rewind_tick >= REWIND_TICKS:
		_show_briefing()


## Render-only: on WON / FAILED a short scene plays before the result card slides in
## (Heist3D._crew_moments choreographs it off beat_time(); the HUD adds the loot tally).
## WON, 4 s: hero camera, each egg's own celebration, the bag tipped out into a counting
## tally, a group cheer. FAILED, 0.55 s + 3.2 s: the "!" and an "eep", a panic hop, the loot
## spilling, the guard's gotcha twirl, then a soft slump with stars and a tear as the camera
## pushes in. Any key, button or tap skips to the card. It is local display timing only
## (fx_card_at), never sim state, so online peers never wait on each other. Tests, bots and
## headless runs get no beat unless beat_forced (the skip test).
const CREW_BEAT := 4.0          # WON
const CREW_BEAT_FAIL := 3.2     # FAILED, after the 0.55 s spotted flash
var _beat_until := -10.0
var _beat_from := -10.0
var beat_forced := false


func _crew_beat(fail := false) -> float:
	if not beat_forced and (test_mode or bot_driven or DisplayServer.get_name() == "headless"):
		return 0.0
	var len := CREW_BEAT_FAIL if fail else CREW_BEAT
	_beat_from = Gfx.now()
	_beat_until = Gfx.now() + len + (0.55 if fail else 0.0)
	return len


## Seconds into the end-of-heist scene (from the win, or from the moment of being spotted),
## or -1 when none is playing.
func beat_time() -> float:
	if not crew_beat_on():
		return -1.0
	return Gfx.now() - _beat_from


## Total length of the end-of-heist scene, card excluded (for the test: 3-5 s).
static func beat_length(fail: bool) -> float:
	return CREW_BEAT_FAIL + 0.55 if fail else CREW_BEAT


## Is the crew-framing beat on screen?
func crew_beat_on() -> bool:
	return state in [State.WON, State.FAILED] and Gfx.now() < fx_card_at and Gfx.now() < _beat_until + 0.1


func _skip_crew_beat() -> void:
	var rem := fx_card_at - Gfx.now()
	fx_card_at = Gfx.now()
	_beat_until = -10.0
	if prog != null and prog.payout_ui != null and prog.payout_ui.get("_t0") != null:
		prog.payout_ui._t0 -= maxf(rem, 0.0)     # the receipt keeps its place after the card


## A loop is over (won, lost or ended): keep its echo combos for the heist's count.
func _bank_combos() -> void:
	for c in level.combos:
		var e: Dictionary = c.duplicate()
		e["loop"] = loop_no
		combo_log.append(e)


func _win() -> void:
	_bank_combos()
	state = State.WON
	lockpick = null
	keypad_open = false
	fx_card_at = Gfx.now() + _crew_beat()
	_play("win")
	last_stars = int(Results.on_win(self)["stars"])    # the heist's 3 star goals (results.gd), saved
	message = "HEIST COMPLETE in loop %d (%d stars)" % [loop_no, last_stars]
	if level.rush:
		rush_ui._bodies_memo.clear()
		rush_ui._last_sum = 0
		rush_ui.finale_at = Gfx.now()
		RushPvp.bank(self)
		rush_ui.settle(true)          # its own pay and result page
	if guide != null and guide.active:
		guide.on_win()                # the guide: remembered as done, never paid
		return
	prog.on_result(self, "won")   # progression hook: payout


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and mouse_look(event):
		if lockpick != null:
			return
		if ping_wheel or emote_wheel or note_wheel:
			ping_aim = (ping_aim + event.relative).limit_length(90.0)
			return
		var v := local_view()
		var k := mouse_sens * look_sens
		v.yaw = wrapf(v.yaw + event.relative.x * k, -PI, PI)
		v.pitch = _clamp_pitch(v.pitch - event.relative.y * k * (-1.0 if invert_y else 1.0))
		return
	if _deal_modal(event):
		return
	if net.reconnecting and _reconnect_input(event):
		return
	if net.watching and state == State.PLAYING and not pause_open and not settings_open and _watch_input(event):
		return
	if not confirm.is_empty():
		_confirm_input(event)
		return
	if settings_open:
		return      # the Settings menu takes its own input
	if pause_open:
		_pause_input(event)
		return
	# rebindable one-shot actions (Settings > Controls): "I'm done" and the camera view
	if not typing_ip and not keypad_open and lockpick == null and event.is_action_pressed("p1_done") and state == State.PLAYING:
		if level.rush and Gfx.now() - rush_ui.voted_at < 0.6:
			return      # (G hammered: the third press took the vote back unseen)
		if level.rush and Gfx.now() - rush_ui.give_at > 3.0 and not done[players.find(rush_ui.seat())]:
			rush_ui.give_at = Gfx.now()      # (a whole round: asked twice)
			return
		if level.rush:
			rush_ui.voted_at = Gfx.now()
			rush_ui.give_at = -10.0
		_pending_bits ^= Actor.END     # toggles "I'm done"; the loop ends when every live player is done
		return
	if not typing_ip and not keypad_open and event.is_action_pressed("p1_camera") and state not in [State.TITLE, State.LOBBY]:
		var lv := local_view()
		if lv.auto_run > 0.0 or lv.auto_raw > 0.0:
			lv.auto_veto = true          # mid-action: the player's choice wins until the action ends
			if not third_person and lv.auto_raw > 0.0:
				return                   # (the auto third-person view: V goes back to first person)
		third_person = not third_person
		local_view().pitch = _clamp_pitch(local_view().pitch)
		local_view().tp_dist = 0.6
		return
	if event is InputEventMouseButton and event.pressed and state == State.PLAYING:
		if lockpick != null and event.button_index == MOUSE_BUTTON_LEFT:
			_lockpick_press()
		look_click()
		return
	if keypad_open and state == State.PLAYING and event is InputEventKey and event.pressed and not event.echo:
		_keypad_key(event.physical_keycode)
		return
	# lock-picking puzzle: E / Space / gamepad A set a pin, Esc / gamepad B gives up
	if lockpick != null and state == State.PLAYING and event.is_pressed() and not event.is_echo():
		if event.is_action_pressed("p1_use") or (event is InputEventKey and event.physical_keycode == KEY_SPACE and not _key_bound(KEY_SPACE)):
			_lockpick_press()
			return
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
			_lockpick_press()
			return
		if (event is InputEventKey and event.physical_keycode in [KEY_ESCAPE, KEY_BACKSPACE]) \
				or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B):
			lockpick = null
			return
	# typing the host's IP address. Gamepad: D-pad up / down spins the last character,
	# right adds one, X deletes, A connects, B goes back.
	if typing_ip and event is InputEventJoypadButton:
		if event.pressed:
			_pad_ip(event.button_index)
		return
	if typing_ip and event is InputEventKey and event.pressed:
		var kc: int = event.physical_keycode
		if kc == KEY_BACKSPACE:
			join_ip = join_ip.left(-1)
		elif kc in [KEY_ENTER, KEY_KP_ENTER]:
			_join()
		elif kc == KEY_ESCAPE:
			_cancel_join()
		elif event.unicode > 0 and join_ip.length() < 40:
			var ch := char(event.unicode)
			if ch in "0123456789.abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-:":
				join_ip += ch
		return
	var k := -1
	if event is InputEventKey and event.pressed and not event.echo:
		k = event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:
		k = _pad_key(event.button_index)
	if k < 0:
		return
	if k in CONFIRM_KEYS and not test_mode and Time.get_ticks_msec() - _state_at < CONFIRM_GRACE_MS:
		return       # a confirm still queued from the last screen: the new one needs a fresh press
	if state != State.PLAYING:
		_menu_sound(k)
	match state:
		State.TITLE:
			if k in [KEY_A, KEY_LEFT]:
				hud.title_sel = posmod(hud.title_sel - 1, job_choices().size())
				menu_sel = 0      # (the cards are the loop heists')
			elif k in [KEY_D, KEY_RIGHT]:
				hud.title_sel = posmod(hud.title_sel + 1, job_choices().size())
				menu_sel = 0
			elif k in [KEY_W, KEY_UP]:
				menu_sel = DemoMode.title_step(menu_sel, -1, TITLE_ITEMS)    # (online / quit rows hidden in the web demo)
			elif k in [KEY_S, KEY_DOWN]:
				menu_sel = DemoMode.title_step(menu_sel, 1, TITLE_ITEMS)
			elif k == KEY_ESCAPE and not DemoMode.web():
				_ask_quit()                  # (a browser page can't quit: Esc does nothing on its title)
			elif k in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
				title_msg = ""
				if DemoMode.title_hidden(menu_sel):
					return
				match menu_sel:
					0:
						var job := choice_job(hud.title_sel)
						if LevelGen.is_dealt(job) and not DemoMode.tier_ok(LevelGen.tier_of(job)):
							title_msg = DemoMode.LOCKED_MSG
							return
						if LevelGen.is_dealt(job) and not prog.tier_unlocked(LevelGen.tier_of(job)):
							title_msg = "Legend jobs open at Crew Rank %d." % LevelGen.tier_info(LevelGen.tier_of(job))["rank"]
							return
						set_players(1)
						modes.use_standard()       # a plain contract, with the modifiers chosen on the Job Board
						with_level_arg(job, func(a: int) -> void: run_cmd("level", a))
					1:
						prog.open_hideout(HideoutBoard.T_JOBS)   # the hideout from the title opens on the Job Board
					2:
						_open_online()
					3:
						_open_online(true)
					4:
						_open_settings()
					5:
						play_intro()
					6:
						rush_ui.learn()
					7:
						_ask_quit()
					8:
						rush_ui.start()
			return
		State.LOBBY:
			if k == KEY_O:
				_open_settings()
			elif k == KEY_ESCAPE and net.active:
				open_esc_menu("lobby")       # Resume / Settings / Leave lobby / Exit game
			elif k == KEY_ESCAPE:
				cancel_deal()                # (still connecting: Esc cancels the join)
				net.leave()
				set_players(1)
				state = State.TITLE
			elif net.active and net.is_host:
				if k in [KEY_W, KEY_UP, KEY_S, KEY_DOWN]:
					lobby_mode = posmod(lobby_mode + (1 if k in [KEY_S, KEY_DOWN] else -1), Modes.MODE_COUNT)
					modes.announce(lobby_mode)       # the crew sees the mode in their lobby at once
				elif k in [KEY_A, KEY_LEFT] and lobby_mode == Modes.STANDARD:   # daily / weekly / spree set the job
					hud.title_sel = posmod(hud.title_sel - 1, lobby_choices().size())
				elif k in [KEY_D, KEY_RIGHT] and lobby_mode == Modes.STANDARD:
					hud.title_sel = posmod(hud.title_sel + 1, lobby_choices().size())
				elif k in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
					var job := choice_job(hud.title_sel)
					if lobby_mode == Modes.STANDARD and LevelGen.is_dealt(job) and not prog.tier_unlocked(LevelGen.tier_of(job)):
						lobby_msg = DemoMode.LOCKED_MSG if DemoMode.active() else "Legend jobs open at Crew Rank %d." % LevelGen.tier_info(LevelGen.tier_of(job))["rank"]
					elif lobby_mode != Modes.STANDARD:
						var why := modes.start(lobby_mode)     # daily / weekly / spree, chosen with W / S
						if why != "":
							lobby_msg = why
					elif net.all_ready():
						modes.use_standard()
						with_level_arg(job, func(a: int) -> void: net.request("level", a))
					else:
						lobby_msg = "Waiting for everyone to be ready."
			elif net.active and k in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
				net.set_ready(not net.seat_ready[net.local_idx])
			return
		State.BRIEFING:
			if k == KEY_O:
				_open_settings()
				return
			if k in CONFIRM_KEYS:
				net.request("start")
			elif k == KEY_BACKSPACE:
				request_undo()          # (asks first right after the loop: request_undo)
			elif k == KEY_BRACKETRIGHT:
				_switch_heist(_step_job(1))
			elif k == KEY_BRACKETLEFT:
				_switch_heist(_step_job(-1))
		State.PLAYING:
			if k == KEY_ESCAPE:
				open_pause()
				return
		State.FAILED:
			if spotted_actor == null and modes.bust_is_final() and k in CONFIRM_KEYS + [KEY_BACKSPACE]:
				prog.open_hideout(HideoutBoard.T_JOBS)    # Crime Spree: a bust is final (the board shows the spree's end)
			elif k in CONFIRM_KEYS:
				net.request("start")
			elif k == KEY_BACKSPACE:
				net.request("undo")
		State.WON:
			if (k == KEY_N or k in CONFIRM_KEYS) and modes.mode() != Modes.STANDARD:
				prog.open_hideout(HideoutBoard.T_JOBS)    # daily / weekly / spree: back to the Job Board
			elif k == KEY_N or k in CONFIRM_KEYS:
				with_level_arg(next_job(), func(a: int) -> void: net.request("level", a), true)
		State.OUT_OF_TURNS:
			if k == KEY_BACKSPACE:
				net.request("undo")
	if k == KEY_M and sfx and not _key_bound(KEY_M):
		sfx.toggle_mute()          # (a key bound to a gameplay action in Settings > Controls wins)
	if k == KEY_ESCAPE and state != State.PLAYING:
		open_pause()
	elif k == KEY_R and state != State.PLAYING:
		_switch_heist(level_index)


# ---------------------------------------------------------------- pause menu & confirm

## Menus confirm with ENTER (SPACE still works); gamepad A confirms, B goes back.
const CONFIRM_KEYS := [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]


## Gamepad buttons as keys. In a loop: Start = pause, RB = "I'm done", R3 = camera
## (A / X / Y / Back are the sim's use / throw / ping / tablet actions).
## Outside a loop: A = confirm, B = back / pause, Back or X = undo, Y = restart the heist,
## LB / RB = change heist (briefing), Start = pause (Settings and the Hideout are in it).
## The deal curtain is modal: while the host proves a job only Cancel works (Esc, Backspace or
## gamepad B / Start). Returns true if the event was taken.
func _deal_modal(event: InputEvent) -> bool:
	if dealing == "":
		return false
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) or not event.is_pressed():
		return false
	if event.is_echo():
		return true
	var mk := _menu_key(event)
	if mk in [KEY_ESCAPE, KEY_BACKSPACE]:
		cancel_deal()          # stop waiting on the fence (the proof finishes in the background)
		_menu_sound(KEY_ESCAPE)
	if is_inside_tree():
		get_viewport().set_input_as_handled()
	return true


func _input(event: InputEvent) -> void:
	if _snap_on:
		_snap_off()      # web: back to the live title before the event is handled
	if crew_beat_on() and event.is_pressed() and not event.is_echo() and (event is InputEventKey
			or event is InputEventJoypadButton or event is InputEventMouseButton or event is InputEventScreenTouch):
		_skip_crew_beat()      # any key: straight to the card (the key does nothing else)
		get_viewport().set_input_as_handled()
		return
	_deal_modal(event)         # before any menu (the Hideout, Settings, the online screens) sees it


## A click during play (a heist, or walking the hideout / the lobby): take the pointer for mouse
## look. On the web the page has already asked for it inside the click (window.echoLook in
## packaging/web/shell.html); the engine's own request, a frame later, is only the fallback.
func look_click() -> void:
	if Touch.on or bot_driven:
		return
	if OS.has_feature("web") and _look_hook == 1:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## True if this mouse motion turns the view: the pointer is locked, or (web) mouse look wants it
## but the browser hasn't given it (refused, or not clicked yet): dragging with a button held.
func mouse_look(event: InputEventMouseMotion) -> bool:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return true
	return _look_want and (event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT)) != 0


## Web, each frame: tells the page whether a click should take the pointer, and shows a short hint
## while the view wants the pointer but doesn't have it (scripts/game.gd _process).
func _web_look(want: bool, delta: float) -> void:
	if _look_hook < 0:
		_look_hook = 1 if JavaScriptBridge.eval("!!(window.echoLook && window.echoLook.want)", true) else 0
	if GameSettings.inst().using_pad and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		want = false      # a gamepad looks with its stick: no lock asked for, no "Click to look around"
	if _look_hook == 1:
		_web_look_ui()
	if want != _look_want:
		_look_want = want
		if _look_hook == 1:
			JavaScriptBridge.eval("window.echoLook.want(%s)" % ("true" if want else "false"), true)
	var off := want and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if _look_failed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_failed = false         # (the lock came after all: next time the hint says "Click" again)
		if _look_hook == 1:
			JavaScriptBridge.eval("window.echoLook.failed = 0", true)
	_look_off = _look_off + delta if off else 0.0
	var show := _look_off > 0.35 and not (curtain != null and curtain.is_up())     # (never over a loading curtain)
	if show and _look_hook == 1 and not _look_failed:
		_look_poll -= delta
		if _look_poll <= 0.0:
			_look_poll = 0.5
			_look_failed = int(JavaScriptBridge.eval("window.echoLook.failed", true)) > 0
	if show and _look_hint == null:
		_make_look_hint()
	if _look_hint != null:
		_look_hint.visible = show
		if show:
			var lbl := _look_hint.get_child(0) as Label
			var txt := "Drag with the mouse to look around · Click to try again" if _look_failed else "Click to look around"
			if lbl.text != txt:
				lbl.text = txt
				_look_hint.reset_size()
			var sz := get_viewport().get_visible_rect().size
			var hy := sz.y * 0.2     # (above the crew member in a third-person view)
			if design_hud != null and is_instance_valid(design_hud):
				for r: Rect2 in design_hud.close_rects():
					hy = maxf(hy, r.end.y + 14.0)     # (under the open tips: it covered the first one's words)
			if hideout_world != null and hideout_world.covers():
				hy = sz.y * 0.7      # (the hideout: the stations' names hang at the top, the goal line is at 0.8)
			_look_hint.position = Vector2((sz.x - _look_hint.size.x) * 0.5, hy)
	if _web_stats and not Touch.on:
		# ?stats: what tools/web/mouse_look_check.mjs reads (window.__echoMouse)
		var hw := hideout_world != null and hideout_world.covers()
		var yaw: float = hideout_world.yaw if hw else (local_view().yaw if views.size() > 0 else 0.0)
		var d := {"want": want, "locked": Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "hint": show, "failed": _look_failed,
			"yaw": snappedf(yaw, 0.0001), "state": "INTRO" if intro != null else state_name(), "hideout": hw,
			"pause": pause_open, "esc": esc_menu_open(), "ask": guide != null and guide.asking, "pad": GameSettings.inst().using_pad,
			"tips": design_hud._tips.size() if design_hud != null else 0}
		var s := JSON.stringify(d)
		if s != _look_probe:
			_look_probe = s
			JavaScriptBridge.eval("window.__echoMouse = %s" % s, true)


var _look_ui := ""


## Web: the UI a click must not take the pointer from (a tip's ×, the lobby's room code), in the
## canvas's pixels, for the page's mousedown (window.echoLook.ui, packaging/web/shell.html).
func _web_look_ui() -> void:
	var rs: Array = []
	if design_hud != null and is_instance_valid(design_hud):
		rs.append_array(design_hud.close_rects())
	var lb = hideout_world.lobby if hideout_world != null and hideout_world.covers() else null
	if lb != null and lb.code_r.size.x > 0.0:
		rs.append(lb._ui.get_global_transform_with_canvas() * lb.code_r)
	var fx := get_viewport().get_final_transform()
	var out: Array = []
	for r: Rect2 in rs:
		var q := fx * r
		out.append([roundi(q.position.x), roundi(q.position.y), roundi(q.size.x), roundi(q.size.y)])
	var js := JSON.stringify(out)
	if js != _look_ui:
		_look_ui = js
		JavaScriptBridge.eval("window.echoLook.ui = %s" % js, true)


func _make_look_hint() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Gfx.PANEL
	sb.border_color = Color(Ui.ACCENT, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 7
	sb.content_margin_bottom = 8
	pc.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", Gfx.bold())
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Gfx.TEXT)
	pc.add_child(lbl)
	layer.add_child(pc)
	_look_hint = pc


## True if the physical key is bound to a rebindable gameplay action.
func _key_bound(kc: int) -> bool:
	var e := InputEventKey.new()
	e.physical_keycode = kc as Key
	for a in GameSettings.DEFAULT_BINDS:
		if InputMap.has_action(a) and InputMap.event_is_action(e, a):
			return true
	return false


## A controller came or went. Offline mid-loop, losing one pauses the game (nobody is steering).
func _on_joy_changed(device: int, connected: bool) -> void:
	if connected:
		if _pad_lost:
			_pad_lost = false
			_push_feed("Controller reconnected. Press Start to resume.")
		return
	if state != State.PLAYING or test_mode or bot_driven or intro != null:
		return
	if not GameSettings.inst().using_pad:
		return            # a keyboard / mouse / touch player: a stray controller going is none of theirs
	_push_feed("Controller disconnected.")
	if not net.active:
		_pad_lost = true
		if not pause_open:
			open_pause("Controller disconnected. Reconnect it, or press Esc to keep playing on keyboard.")


## Closes the game: background proofs are told to stop first, so quitting never waits on them.
## Audio is stopped a few frames before the tree goes, so the audio thread lets go of every
## playback (they were reported as leaked at exit). `code`: the process exit code.
func quit_game(code := 0) -> void:
	LevelGen.abort_deals()
	# online: say goodbye first (the crew frees our seat at once / sees "The host left"), give
	# the packet a moment to go out, then close the link (leave() also clears user://rejoin.cfg,
	# so the next launch doesn't offer "Rejoin")
	var online: bool = net != null and (net.active or net.reconnecting)
	if online:
		net.say_goodbye()
	if sfx != null:
		sfx.shutdown()
	if is_inside_tree():
		if online:
			await get_tree().create_timer(0.15, true, false, true).timeout
			if net.multiplayer.multiplayer_peer != null:
				net.multiplayer.multiplayer_peer.poll()
		for i in 3:
			await get_tree().process_frame
	if online:
		net.leave()
	get_tree().quit(code)


func _pad_key(b: int) -> int:
	var in_loop := state == State.PLAYING
	var menu := state in [State.TITLE, State.LOBBY]
	match b:
		JOY_BUTTON_START: return KEY_ENTER if menu else KEY_ESCAPE
		JOY_BUTTON_A: return -1 if in_loop else KEY_ENTER
		JOY_BUTTON_B: return -1 if in_loop else KEY_ESCAPE
		JOY_BUTTON_BACK: return -1 if in_loop else KEY_BACKSPACE
		JOY_BUTTON_X: return -1 if in_loop or menu else KEY_BACKSPACE    # undo (X clears in every menu)
		JOY_BUTTON_Y: return -1 if in_loop or menu else KEY_R            # restart the heist
		JOY_BUTTON_LEFT_SHOULDER: return KEY_BRACKETLEFT if state == State.BRIEFING else -1
		JOY_BUTTON_RIGHT_SHOULDER:     # in a loop: "I'm done" (InputMap action p1_done)
			return KEY_BRACKETRIGHT if state == State.BRIEFING else -1
		JOY_BUTTON_RIGHT_STICK: return -1
		JOY_BUTTON_DPAD_LEFT: return KEY_LEFT
		JOY_BUTTON_DPAD_RIGHT: return KEY_RIGHT
		JOY_BUTTON_DPAD_UP: return -1 if in_loop else KEY_UP
		JOY_BUTTON_DPAD_DOWN: return -1 if in_loop else KEY_DOWN
	return -1


## A menu key from a key press or a gamepad button (A = Enter, B / Start = Esc, D-pad = arrows).
func _menu_key(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		return event.physical_keycode
	if event is InputEventJoypadButton and event.pressed:
		return {JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN, JOY_BUTTON_DPAD_LEFT: KEY_LEFT,
			JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT, JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE,
			JOY_BUTTON_START: KEY_ESCAPE}.get(event.button_index, -1)
	return -1


## A soft click for moving through a menu, a brighter one to confirm, a low one to go back.
func _menu_sound(k: int) -> void:
	if k in [KEY_W, KEY_S, KEY_A, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
		_play_ui("lever", -14.0, 1.6)
	elif k in CONFIRM_KEYS:
		_play_ui("button", -9.0, 1.3)
	elif k in [KEY_ESCAPE, KEY_BACKSPACE]:
		_play_ui("button", -11.0, 0.8)


## The Esc menu rows: [id, label, enabled, note].
func pause_items() -> Array:
	var items: Array = [["resume", "Resume", true, ""], ["settings", "Settings", true, ""]]
	if state in [State.BRIEFING, State.FAILED, State.WON, State.OUT_OF_TURNS] and prog != null:
		items.insert(1, ["hideout", "Hideout", true, ""])     # H on the keyboard; the gamepad's way in
	if state == State.PLAYING:
		var ok := not net.active or net.is_host or net.desynced     # (an out-of-sync client may ask the host)
		items.append(["restart", "Restart loop" if not level.rush else "Restart round", ok, "" if ok else "host only"])
	if guide != null and guide.active and not net.active:
		items.append(["skip_guide", "Skip the guide", true, ""])     # (the guided tutorial: asks first)
	items.append(["title", "Leave to title", true, "leaves the online crew" if net.active else ""])
	if not DemoMode.web():
		items.append(["quit", "Exit game", true, ""])     # (as on the Esc menu, esc_menu.gd: a browser page can't quit)
	return items


## `note`: a line under the title saying why the game paused by itself ("" for a plain Esc).
func open_pause(note := "") -> void:
	pause_open = true
	pause_note = note
	pause_sel = 0
	tablet_up = false
	ping_wheel = false
	_ping_down = -1.0
	emote_wheel = false
	GameSettings.inst().clear_toggles()


## Alt-tab or minimise mid-loop: offline, the loop pauses instead of running on unseen (with
## the police clock ticking and nobody steering). Online the lockstep never pauses.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()                    # the window's X: no waiting on a background proof, audio let go first
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused = false
		if test_mode or bot_driven or intro != null:
			return
		if net.active:
			# online the crew plays on: when this player comes back, the pause card says so
			_away = state in [State.PLAYING, State.BRIEFING, State.REWIND]
		elif state == State.PLAYING and not pause_open:
			open_pause("Paused while the game was in the background.")
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		focused = true
		if _away:
			_away = false
			if net.active and state == State.PLAYING and not pause_open and not settings_open and intro == null:
				open_pause("You were away. Your crew kept playing.")
		if not net.active and loop_choice != null and loop_choice.mode() == LoopChoice.CHOICE \
				and not bool(loop_choice.st["fired"]):
			loop_choice.st["left"] = LoopChoice.COUNT     # back from another window: a full 3 s to choose


func _pause_input(event: InputEvent) -> void:
	var items := pause_items()
	pause_sel = clampi(pause_sel, 0, items.size() - 1)
	var mk := _menu_key(event)
	if mk in CONFIRM_KEYS and not items[pause_sel][2]:
		_play_ui("drop", -8.0, 0.8)     # a greyed-out row: a dull thud, nothing happens
	elif mk >= 0:
		_menu_sound(mk)
	match mk:
		KEY_W, KEY_UP:
			pause_sel = posmod(pause_sel - 1, items.size())
		KEY_S, KEY_DOWN:
			pause_sel = posmod(pause_sel + 1, items.size())
		KEY_ESCAPE:
			pause_open = false
			_pad_lost = false
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if items[pause_sel][2]:
				_pause_pick(items[pause_sel][0])


func _pause_pick(id: String) -> void:
	match id:
		"resume":
			pause_open = false
			_pad_lost = false
		"settings":
			_open_settings()
		"skip_guide":
			ask_confirm("Skip the guide?", "You can play it again any time from Guide on the title screen.", "Skip the guide",
				func() -> void:
					pause_open = false
					guide.skip())
		"hideout":
			pause_open = false
			prog.open_hideout(prog.hideout.T_WARDROBE if level != null and level.rush else -1 if state == State.BRIEFING else 0)
		"restart":
			ask_confirm("Restart this loop?", ("The whole crew goes back to the briefing." if net.active
				else "Back to the briefing.") + " This loop's moves are thrown away.", "restart",
				func() -> void:
					pause_open = false
					net.request("briefing"))
		"title":
			var body := "You'll leave the online crew." if net.active else "Your progress on this heist ends here."
			var note: String = prog.walk_away_note(self)
			if note != "":
				body += "\n" + note
			ask_confirm("Leave to the title?", body, "leave", _leave_to_title)
		"quit":
			var qbody := "Your crew, cash and unlocks are saved."
			if net.active:
				qbody += " You'll leave the online crew."
			if state == State.PLAYING or (state == State.BRIEFING and not recordings.is_empty()):
				qbody += "\nThis heist's loops so far end here."
			ask_confirm("Quit Take It Back?", qbody, "quit", quit_game)


func _leave_to_title() -> void:
	_reset_ui()
	hud.title_sel = level_index if level_index != Rush.JOB else 0
	if net.active:
		net.leave()
		set_players(1)
		title_msg = "You left the online game."
	if state == State.PLAYING:
		_show_briefing()
	state = State.TITLE


## Title: QUIT (or Esc / gamepad B) asks first, then closes the game.
func _ask_quit() -> void:
	ask_confirm("Quit Take It Back?", "Your crew, cash and unlocks are saved.", "quit", quit_game)


func ask_confirm(title: String, body: String, yes: String, action: Callable) -> void:
	confirm = {"title": title, "body": body, "yes": yes, "do": action}


func _confirm_input(event: InputEvent) -> void:
	var k := _menu_key(event)
	if k >= 0:
		_menu_sound(k)
	if k in [KEY_ENTER, KEY_KP_ENTER]:
		var act: Callable = confirm["do"]
		confirm = {}
		act.call()
	elif k == KEY_ESCAPE:
		confirm = {}


## [ ]: the neighbouring choice (training heist / difficulties; locked tiers skipped).
func _step_job(dir: int) -> int:
	var ch := job_choices().filter(func(j): return not LevelGen.is_dealt(j) or prog.tier_unlocked(LevelGen.tier_of(j)))
	var at := ch.find(level_index)
	if at < 0:
		return ch[0]
	return ch[posmod(at + dir, ch.size())]


## [ ] / R: another heist (or this one again). Asks first if leaving settles something.
func _switch_heist(i: int) -> void:
	var go := func() -> void: with_level_arg(i, func(a: int) -> void: net.request("level", a))
	var note: String = prog.walk_away_note(self)
	if note == "":
		go.call()
	else:
		ask_confirm("Leave this attempt?", note, "leave", go)


# ---------------------------------------------------------------- views & cameras

func _process(delta: float) -> void:
	if not WebProf.on:
		_process_body(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_body(delta)
	WebProf.add("game", Time.get_ticks_usec() - t0)


## (?stats) the state named in the [stats] lines: LOADING while the load curtain or the page's
## start screen covers the screen (a level build and its shader warm-up; tools/web/*_check.mjs
## file those frames apart from the scene's own frame rate), INTRO for the film.
func _stats_state() -> String:
	if intro != null:
		return "INTRO"
	if (curtain != null and curtain.is_up()) or not _boot_reported:
		return "LOADING"     # (not _boot_reported: the page's start screen is still up, scripts/web_boot.gd)
	return State.keys()[state]


## Browser, solo only: at most WEB_SOLO_STEPS sim ticks per frame. A slow frame made the next
## one run 3-4 ticks to catch up (10-17 ms on a mid-range phone), which made that frame slow
## too. Below 30 fps the solo game now runs a little slower than real time instead (the sim
## counts ticks, not seconds: the same inputs give the same heist). Online it never applies:
## lockstep needs every machine at 60 ticks a second (net.gd catches up there).
const WEB_SOLO_STEPS := 2
var _steps_before := -1


func _web_catch_up_cap() -> void:
	var want: bool = not net.active and Engine.physics_ticks_per_second == 60
	if want and _steps_before < 0:
		_steps_before = Engine.max_physics_steps_per_frame
		Engine.max_physics_steps_per_frame = mini(WEB_SOLO_STEPS, _steps_before)
	elif not want and _steps_before >= 0:
		Engine.max_physics_steps_per_frame = _steps_before
		_steps_before = -1


func _process_body(delta: float) -> void:
	WebProf.mark()
	if net.watching and state == State.PLAYING:
		_follow_watched()
	if not _boot_reported and ((level != null and not ShaderWarm.busy() and not (intro != null and intro.warming())) or Time.get_ticks_msec() > 90000):
		_boot_reported = true     # (the browser: the page's start screen stays up while the title's and the intro's shaders compile)
		WebBoot.step("first_frame")
	if OS.has_feature("web"):
		_web_title_snapshot(delta)
		_web_catch_up_cap()
		_web_first_load()
		if _web_stats:
			var now_us := Time.get_ticks_usec()
			if _ft_at > 0:
				_ft.append((now_us - _ft_at) / 1000.0)
			_ft_at = now_us
		if _web_stats and not _web_hid_ui:
			_web_hid_ui = true
			WebProf.on = true
			add_child(FrameProbe.new())     # (where a whole frame's time goes: f_* in the cpu ms/frame line)
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--web-hide="):
					var want := a.get_slice("=", 1).split(",")
					if "hud" in want:
						hud.visible = false
					if "layers" in want:
						for c in hud.get_children():
							if c is Control:
								c.visible = false
					if "dhud" in want:
						for c in get_children():
							if c is CanvasLayer:
								for d in c.get_children():
									if d is DesignHud:
										d.visible = false
					if "busfx" in want:
						for b in AudioServer.bus_count:
							for e in AudioServer.get_bus_effect_count(b):
								AudioServer.set_bus_effect_enabled(b, e, false)
					if "audio" in want:
						var stop_all := func() -> void:
							for n in get_tree().root.find_children("*", "", true, false):
								if n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D:
									n.stop()
									n.stream_paused = true
						get_tree().create_timer(1.0).timeout.connect(stop_all)
						var tm := Timer.new()
						tm.wait_time = 1.0
						tm.autostart = true
						tm.timeout.connect(stop_all)
						add_child(tm)
					if "ui" in want:
						for c in get_children():
							if c is CanvasLayer:
								c.visible = false
		if _web_stats:
			_web_stats_t -= delta
			if _web_stats_t <= 0.0:
				_web_stats_t = 2.0
				var fts := PackedStringArray()
				for v in _ft:
					fts.append("%.1f" % v)
				print("[stats] ft %s %s" % [_stats_state(), " ".join(fts)])
				_ft.clear()
				print("[stats] %s fps %d  draws %d  tris %d  objects %d  process %.1f ms  physics %.1f ms" % [_stats_state(),
					Engine.get_frames_per_second(),
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
					Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
					Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
					Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
					Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
				var rt := []
				for v in views:
					if v.active:
						RenderingServer.viewport_set_measure_render_time(v.vp.get_viewport_rid(), true)
						rt.append("view %.1f" % RenderingServer.viewport_get_measured_render_time_cpu(v.vp.get_viewport_rid()))
				RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
				print("[stats] render cpu ms: %s  root %.1f  setup %.1f" % [rt, RenderingServer.viewport_get_measured_render_time_cpu(
					get_viewport().get_viewport_rid()), RenderingServer.get_frame_setup_time_cpu()])
				# draws per viewport and kind: the 3D view's scene / shadow passes, every canvas
				var dc := []
				var vps: Array = [["root", get_viewport().get_viewport_rid()]]
				for v in views:
					if v.active:
						vps.append(["view", v.vp.get_viewport_rid()])
				for e in vps:
					dc.append("%s 3d %d (obj %d) shadow %d canvas %d" % [e[0],
						RenderingServer.viewport_get_render_info(e[1], RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
						RenderingServer.viewport_get_render_info(e[1], RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
						RenderingServer.viewport_get_render_info(e[1], RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
						RenderingServer.viewport_get_render_info(e[1], RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)])
				if heist._static_merge != null and is_instance_valid(heist._static_merge):
					dc.append("merged %d nodes into %d meshes" % [heist._static_merge.merged_nodes, heist._static_merge.merged_draws])
				print("[stats] draws: ", " | ".join(dc))
				if state == State.PLAYING and heist._static_merge != null and is_instance_valid(heist._static_merge) \
						and heist._static_merge._live and _merge_told != heist._static_merge:
					_merge_told = heist._static_merge     # (once a heist: what still draws on its own, and why)
					print("[stats] unmerged surfaces: ", heist._static_merge.report())
				var live := []
				for sv: SubViewport in get_tree().root.find_children("*", "SubViewport", true, false):
					if sv.render_target_update_mode == SubViewport.UPDATE_ALWAYS or sv.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE:
						live.append("%s %dx%d%s%s" % [String(sv.get_parent().name).left(14), sv.size.x, sv.size.y,
							"" if sv.disable_3d else " 3D", " always" if sv.render_target_update_mode == SubViewport.UPDATE_ALWAYS else " visible"])
				print("[stats] viewports ", live)
				print("[stats] memory MB: static %.0f  peak %.0f  textures %.0f  buffers %.0f  video %.0f" % [
					Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0,
					Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
					Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
					Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
				print("[stats] cpu ms/frame: ", WebProf.dump(Engine.get_process_frames() - _prof_f0))
				if state == State.PLAYING and not _geo_dumped:
					_geo_dumped = true
					print("[stats] census: ", FrameProbe.census(get_tree().root))
					if "split" in str(OS.get_cmdline_user_args()):
						for fp in get_children():
							if fp is FrameProbe:
								(fp as FrameProbe).split()
					var cam_p: Vector3 = local_view().cam.global_position
					var rows := []
					for top in heist.get_children():
						var n := 0
						var surf := 0
						var near := 0
						var stack: Array = [top]
						while not stack.is_empty():
							var nd: Node = stack.pop_back()
							if nd is Node3D and not nd.visible:
								continue
							stack.append_array(nd.get_children())
							if nd is GeometryInstance3D:
								var gi: GeometryInstance3D = nd
								var m: Mesh = null
								if gi is MeshInstance3D:
									m = gi.mesh
								elif gi is MultiMeshInstance3D and gi.multimesh != null:
									m = gi.multimesh.mesh
								var sc: int = m.get_surface_count() if m != null else 1
								n += 1
								surf += sc
								var d := gi.global_position.distance_to(cam_p)
								if gi.visibility_range_end <= 0.0 or d < gi.visibility_range_end:
									near += sc
						if surf > 100:
							var kids := {}
							for k in top.get_children():
								var ks := 0
								var kn := 0
								var st2: Array = [k]
								while not st2.is_empty():
									var q: Node = st2.pop_back()
									st2.append_array(q.get_children())
									if q is MeshInstance3D and q.mesh != null:
										ks += q.mesh.get_surface_count(); kn += 1
									elif q is MultiMeshInstance3D and q.multimesh != null and q.multimesh.mesh != null:
										ks += q.multimesh.mesh.get_surface_count(); kn += 1
								var key := "%s %s" % [k.get_class(), String(k.name).rstrip("0123456789@").left(20)]
								if k is MultiMeshInstance3D and k.multimesh != null and k.multimesh.mesh != null:
									var mm_m: Mesh = k.multimesh.mesh
									key = "MM %s %s n%d" % [mm_m.get_class(), mm_m.get_aabb().size.snapped(Vector3.ONE * 0.1), k.multimesh.instance_count]
								var cur: Array = kids.get(key, [0, 0, 0])
								kids[key] = [cur[0] + 1, cur[1] + kn, cur[2] + ks]
							for key in kids:
								print("[geo]   in %s: %s x%d nodes %d surf %d" % [top.name, key, kids[key][0], kids[key][1], kids[key][2]])
						if surf > 0:
							rows.append([surf, near, "%s(%s) <%s> nodes %d surf %d inrange %d" % [top.name, top.get_class(), top.get_meta("b", "?"), n, surf, near]])
					rows.sort_custom(func(a, b): return a[1] > b[1])
					for r in rows.slice(0, 25):
						print("[geo] ", r[2])
					var by_b := {}
					for top in heist.get_children():
						var k := str(top.get_meta("b", "?"))
						by_b[k] = int(by_b.get(k, 0)) + 1
					print("[geo] top-level nodes per builder: ", by_b)
				_prof_f0 = Engine.get_process_frames()
				var g := GameSettings.inst()
				print("[stats] settings aa %s shadows %s glow %s scale %s fps_limit %s | still %d web_lite %s | args %s" % [g.get_v("aa"), g.get_v("shadows"),
					g.get_v("glow"), g.get_v("render_scale"), g.get_v("fps_limit"), _still_frames, heist.web_lite, OS.get_cmdline_user_args()])
				print("[stats] still resets ", _still_resets.keys().slice(-12), " ", _still_resets.values().slice(-12))
				if "glyphs" in str(OS.get_cmdline_user_args()):
					print("[stats] glyphs ", Gfx.glyph_dump())     # (?stats&hide=glyphs: for tools/bake_phone_fonts.gd)
	WebProf.lap("g_web")
	_poll_deal()
	if level == null or test_mode:
		return
	if intro != null and not intro.warming():     # (the browser: the title's warm-up runs beside the film's, behind the page)
		for v in views:
			v.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED     # hidden under the film
		return
	var playing := state == State.PLAYING
	var menu_up := pause_open or settings_open or not confirm.is_empty() or esc_menu_open()
	var walk_hideout := hideout_world != null and hideout_world.walking()
	var want_mouse := Input.MOUSE_MODE_CAPTURED if (playing or walk_hideout) and not menu_up else Input.MOUSE_MODE_VISIBLE
	if Touch.on:
		want_mouse = Input.MOUSE_MODE_VISIBLE      # a phone: fingers look and move (scripts/touch_controls.gd)
	if OS.has_feature("web"):
		_web_look(want_mouse == Input.MOUSE_MODE_CAPTURED and not bot_driven, delta)
	if OS.has_feature("web") and want_mouse == Input.MOUSE_MODE_CAPTURED and Input.mouse_mode != want_mouse:
		# a browser only grants pointer lock on a click (game input: a click recaptures it); when
		# Esc gives the pointer back to the page mid-heist, pause instead of asking again
		# (walking the hideout: just wait for the next click)
		if _web_locked and not bot_driven and playing:
			open_pause()
		elif _web_locked and not bot_driven and walk_hideout:
			open_esc_menu("hideout")     # the browser's Esc took the pointer back: the hideout's menu
			esc_menu.hold_open()
		_web_locked = false
		want_mouse = Input.mouse_mode
	elif OS.has_feature("web"):
		_web_locked = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != want_mouse and DisplayServer.window_is_focused() and not bot_driven:
		Input.mouse_mode = want_mouse
	if hideout_world != null and hideout_world.covers():
		return      # the walkable hideout covers the screen: the heist under it neither updates nor renders
	WebProf.lap("g_mouse")
	_turn_input(delta)
	WebProf.lap("g_turn")
	# a co-op device that needs more hands: a dull rattle the moment you try it short-handed
	var need_me: Actor = local_view().actor
	var need: Vector2i = level.coop_need(need_me, ghosts + lives) if playing and need_me != null else Vector2i.ZERO
	if need != Vector2i.ZERO and _need_prev == Vector2i.ZERO:
		_play_ui("rattle", -8.0, 1.15)
	_need_prev = need
	if lockpick != null and not lockpick.done:
		# interrupted (shoved away, cuffed, a crewmate's echo opened it, the loop ended): close it
		var lp_me: Actor = local_view().actor
		if not playing or lp_me == null or lp_me.cuffed or level.locked_safe_near(lp_me) == null:
			lockpick = null
	if keypad_open and (not playing or _keypad_near().is_empty()):
		keypad_open = false
	if lockpick != null:
		var me: Actor = local_view().actor
		lockpick.blind = me == null or level.spotter_for(me) == null
		lockpick.update(delta)
		if lockpick.done and Gfx.now() - lockpick.done_at > 0.5:
			lockpick = null
	var self_layers := {}
	for v in views:
		if v.actor and playing:
			self_layers[v.actor] = L_SELF[v.player]
	heist.self_layers = self_layers
	if state == State.TITLE and Ui.compact:
		title_scene.gap = hud.title_gap(job_choices().size())
		title_scene.aspect = Hud.W / maxf(Hud.H, 1.0)
	if state == State.TITLE and title_scene.redress():
		_still_frames = 0
		_still_resets["clothes"] = int(_still_resets.get("clothes", 0)) + 1
	var crew_title := state == State.TITLE and title_scene.ready_to_show()
	heist.ceiling_visible = playing or crew_title
	heist.hide_all_actors = state == State.TITLE
	heist.focus_actor = local_view().actor if lockpick != null else null
	heist.guided = guided_labels
	heist.viewer = local_view().actor
	heist.eyes.clear()
	for v in views:
		if v.active and v.actor and playing:
			var cam: Vector3 = v.cam.global_position
			var focus: Vector3 = Heist3D.p3(heist.render_pos(v.actor), TP_PIVOT) if third_person or v.auto_k > 0.0 else cam
			heist.eyes.append({"cam": cam, "focus": focus, "me": v.actor, "tight": v.tight})
	heist.set_overhead(not playing and state != State.FAILED and state != State.WON and not crew_title)
	if heist.web_lite:
		for v in views:     # browser: first person sees to the fog's end only (Heist3D.WEB_FAR)
			v.cam.far = Heist3D.WEB_FAR if playing else 4000.0
	heist.fog_overview = state == State.BRIEFING     # the overview shows only what the crew has scouted
	WebProf.lap("g_pre")
	var _ht := Time.get_ticks_usec()
	# web lite: while the title's map is a held still picture (_title_still, the view doesn't
	# render) its 3D needn't animate either; it picks up again the frame the view draws again
	if not (_still_frames > 8 and _title_still_ok()):
		heist.update(delta, ghosts + lives, pings, playing or state == State.REWIND)
		title_scene.update(delta, crew_title)
	if WebProf.on:
		WebProf.add("heist3d", Time.get_ticks_usec() - _ht)
	WebProf.mark()
	_layout_views()
	WebProf.lap("g_layout")
	_update_cameras(delta)
	WebProf.lap("g_cams")
	heist.view_pos = local_view().cam.global_position
	for v in views:
		_update_bob(v, delta)
		_update_held_view(v)
		_update_fp_arms(v)
	WebProf.lap("g_bob")
	_refresh_minimap(delta)
	WebProf.lap("g_minimap")


## The minimap's static floor/walls are recorded once; the moving parts are
## re-recorded and the viewport re-rendered only MINIMAP_HZ times a second.
func _refresh_minimap(delta: float) -> void:
	if state in [State.TITLE, State.LOBBY] or (state == State.PLAYING and not tablet_up):
		return
	_minimap_t -= delta
	if _minimap_t > 0.0 or Gfx.busy_frame():
		return      # (due on a sim tick's frame: the next frame)
	# staggered: the map's moving parts and the crew markers are re-recorded on
	# alternate half-periods, so no single frame pays for the whole tablet
	# the briefing has no sim ticking under it: only the items' bob and the plan marks move,
	# so the map refreshes at a third of the rate (each refresh was a ~3 ms frame on Legend)
	_minimap_t = 0.5 / (MINIMAP_HZ / 3.0 if state == State.BRIEFING else MINIMAP_HZ)
	_minimap_phase = not _minimap_phase
	if _minimap_phase:
		level.queue_redraw()
	else:
		if overlay:
			overlay.queue_redraw()
		for a in actor_layer.get_children():
			a.queue_redraw()
	minimap_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _layout_views() -> void:
	var win := Vector2(get_window().size)
	if win.x < 2.0 or win.y < 2.0:
		return     # minimised: keep the last size (a 0 x 0 viewport errors out and loses its buffers)
	# any aspect (stretch "expand"): the 3D view fills the window; the HUD canvas grows
	# past 1152 x 648 on the long axis and lays itself out from the edges
	var ui := Gfx.ui_size(hud)
	Hud.W = ui.x
	Hud.H = ui.y
	var scale := minf(win.x / ui.x, win.y / ui.y)
	for v in views:
		v.active = v.index == net.local_idx
		v.rect = Rect2(0, 0, Hud.W, Hud.H)
		var want := Vector2i((v.rect.size * scale).round())
		if not v.active:
			# another seat's view: never drawn here (each PC shows only its own player), so it keeps
			# a token size of the same shape, not three more full-screen render targets (~7 MB
			# each at 1600 x 900; the phone's memory budget)
			want = Vector2i(maxi(2, want.x / 16), maxi(2, want.y / 16))
		if v.vp.size != want:
			v.vp.size = want
			_still_frames = 0
			_still_resets["size"] = int(_still_resets.get("size", 0)) + 1
		var mode := SubViewport.UPDATE_ALWAYS if v.active and not (hideout_world != null and hideout_world.covers()) \
			else SubViewport.UPDATE_DISABLED     # the walkable hideout covers the screen: no heist render
		if mode == SubViewport.UPDATE_ALWAYS and v.active and _title_still():
			mode = SubViewport.UPDATE_DISABLED     # web: the title's map is a still picture once the camera settles
		if mode == SubViewport.UPDATE_ALWAYS and heist.web_lite and state == State.BRIEFING and Ui.lite:
			# built-in GPU in the browser: the planning overview's 3D at 30 Hz (it drew the whole
			# map, under the fog too, every frame); the briefing panels and input stay at 60
			mode = SubViewport.UPDATE_ONCE if Engine.get_process_frames() % 2 == 0 else SubViewport.UPDATE_DISABLED
			v.vp.render_target_update_mode = mode
			continue
		if v.vp.render_target_update_mode != mode:
			v.vp.render_target_update_mode = mode


## Sizes the tablet's map texture to the level's shape (maps may be any size).
func _fit_tablet() -> void:
	var px := Vector2(level.w, level.h) * Level.TILE
	var k := minf(MINIMAP_PX.x / px.x, MINIMAP_PX.y / px.y)
	minimap_vp.size = Vector2i((px * k).ceil())
	minimap_vp.canvas_transform = Transform2D().scaled(Vector2.ONE * k)
	minimap_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _overhead_xform() -> Transform3D:
	var c := heist.center3()
	if state == State.BRIEFING:
		return _briefing_xform(replay_on())
	var zoom := maxf(1.0, maxf(level.w / 32.0, level.h / 17.0) * 0.92)   # bigger maps: pull back
	var t := Transform3D(Basis(), c + Vector3(0, 38 * zoom, 24 * zoom))
	return t.looking_at(c + Vector3(0, 0, 2.0), Vector3.UP)


## The briefing overview: the whole map fitted into the free area to the right of the
## briefing card and above the LOADOUT card (any map size, any view aspect).
func _briefing_xform(replay := false) -> Transform3D:
	var c := heist.center3()
	var aspect := 16.0 / 9.0
	var vfov := fov
	for v in views:
		if v.active:
			aspect = v.rect.size.x / maxf(v.rect.size.y, 1.0)
			vfov = v.cam.fov
			break
	# free area, in 0..1 of the view (HUD: briefing card ends at x 414; loadout card top at
	# H - 50 - 108 - 22 * crew rows; timeline below)
	var bottom := 0.86
	if level.gear != null:
		bottom = (Hud.H - 50.0 - 108.0 - 22.0 * mini(players.size(), 3) - 14.0) / Hud.H
	var goal := Rect2(Vector2(436.0 / Hud.W, 74.0 / Hud.H), Vector2.ZERO)
	goal.end = Vector2(1.0 - 20.0 / Hud.W, bottom)
	if replay:
		# the Rewind replay (loop_choice.gd): the briefing card is hidden, so the map centres in
		# the room between the replay's banner and its buttons
		goal = Rect2(Vector2(40.0 / Hud.W, 186.0 / Hud.H), Vector2.ZERO)
		goal.end = Vector2(1.0 - 40.0 / Hud.W, (Hud.H - 130.0) / Hud.H)
	# the same view every frame of a briefing: fitted again only when its inputs change
	# (the replay frames where the loop happened: every route and guard walk, not the whole
	# building, most of it unscouted and black)
	var box := Rect2(0, 0, level.w * Level.TILE, level.h * Level.TILE)
	if replay and loop_choice != null:
		box = loop_choice.replay_bounds(box)
		c = Heist3D.p3(box.get_center())
	elif fog != null:
		box = _scouted_bounds(box)
		c = Heist3D.p3(box.get_center())
		# a map about as tall as it is wide stands in the clear column between the briefing card
		# and the cards on the right, all the way down
		var col_w := Hud.W - 392.0 - 436.0
		if box.size.x < box.size.y * 1.35 and col_w > 240.0 and not Ui.compact:
			goal = Rect2(436.0 / Hud.W, 74.0 / Hud.H, col_w / Hud.W, (Hud.H - 74.0 - 70.0) / Hud.H)
		elif not Ui.compact and bottom * Hud.H - 194.0 > 150.0:
			goal.position.y = 194.0 / Hud.H        # a wide one sits between the Mastery and Loadout cards
			goal.end.y = bottom
	var key := [level, c, aspect, vfov, goal, box]
	if key == _brief_key:
		return _brief_xf
	_brief_key = key
	var basis := Transform3D().looking_at(Vector3(0, -38, -24), Vector3.UP).basis
	var fwd := -basis.z
	var tan_v := tan(deg_to_rad(vfov) * 0.5)
	var tan_h := tan_v * aspect
	var corners: Array[Vector3] = []
	for y in [0.0, Heist3D.WALL_H]:
		for x in [box.position.x * Heist3D.S, box.end.x * Heist3D.S]:
			for z in [box.position.y * Heist3D.S, box.end.y * Heist3D.S]:
				corners.append(Vector3(x, y, z))
	var pos := c - fwd * 40.0
	for it in 16:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for q in corners:
			var l: Vector3 = (q - pos) * basis      # into camera space (basis is orthonormal)
			var depth := maxf(-l.z, 0.1)
			var uv := Vector2(0.5 + 0.5 * l.x / (depth * tan_h), 0.5 - 0.5 * l.y / (depth * tan_v))
			lo = lo.min(uv)
			hi = hi.max(uv)
		var d := (c - pos).dot(fwd)
		var k := maxf((hi.x - lo.x) / goal.size.x, (hi.y - lo.y) / goal.size.y)
		var off := (lo + hi) * 0.5 - goal.get_center()
		pos += basis.x * (off.x * 2.0 * d * tan_h) - basis.y * (off.y * 2.0 * d * tan_v)
		pos -= fwd * (d * (k - 1.0))
	_brief_xf = Transform3D(basis, pos)
	return _brief_xf


## What the briefing looks at: the rooms scouted so far with a margin of the dark plateau round
## them, growing with each loop. Framing the whole building left a first loop's few lit rooms
## the size of a stamp in the corner of an empty black slab.
func _scouted_bounds(whole: Rect2) -> Rect2:
	if fog.version == _scout_v and _scout_lv == level:
		return _scout_box
	_scout_v = fog.version
	_scout_lv = level
	_scout_box = whole
	var lo := Vector2i(level.w, level.h)
	var hi := Vector2i(-1, -1)
	for y in level.h:
		for x in level.w:
			if fog.is_seen(Vector2i(x, y)):
				lo = lo.min(Vector2i(x, y))
				hi = hi.max(Vector2i(x, y))
	if hi.x < 0:
		return whole
	var b := Rect2(Vector2(lo) * Level.TILE, Vector2(hi - lo + Vector2i.ONE) * Level.TILE).grow(SCOUT_MARGIN * Level.TILE)
	# never closer than a few rooms: the first loop knows little more than the way in
	var least := Vector2(minf(SCOUT_LEAST.x * Level.TILE, whole.size.x), minf(SCOUT_LEAST.y * Level.TILE, whole.size.y))
	var size := b.size.max(least)
	_scout_box = Rect2(b.get_center() - size * 0.5, size)
	return _scout_box


const SCOUT_MARGIN := 1.0                # tiles of plateau round the scouted rooms
const SCOUT_LEAST := Vector2(14, 14)     # tiles: the smallest area the briefing frames
var _scout_v := -1
var _scout_lv: Level
var _scout_box := Rect2()
var _brief_key: Array = []
var _brief_xf := Transform3D()


## Head bob and footsteps, driven by distance actually walked (render-only).
## One step per half cycle of v.bob; the head is lowest when a foot lands.
func _update_bob(v: PlayerView, delta: float) -> void:
	var spd := 0.0
	if state == State.PLAYING and v.actor and freeze_ticks == 0:
		spd = v.actor.vel.length() * 60.0 * Heist3D.S        # m/s
	v.bob_amp = move_toward(v.bob_amp, clampf(spd / 4.0, 0.0, 1.25), delta / 0.15)
	var stride := 0.72 if spd < 4.6 else 0.95                  # metres per step
	var before := v.bob
	v.bob += spd * delta / stride * PI
	if floorf(before / PI) != floorf(v.bob / PI) and v.active:
		_play("step", 0.0 if spd < 4.6 else 4.0, 1.0 if spd < 4.6 else 1.08)
		if v.actor.held != null:
			_play("carry")       # the loot jingles as you walk


func _fps_xform(v: PlayerView) -> Transform3D:
	var p := heist.render_pos(v.actor)
	var amp := v.bob_amp if GameSettings.inst().get_b("head_bob") else 0.0
	var y := -cos(2.0 * v.bob) * 0.01 * amp     # 2 cm peak to peak, trough at each footfall
	var x := sin(v.bob) * 0.01 * amp            # 1 cm side to side, once per stride
	var t := Transform3D()
	t.basis = Basis.from_euler(Vector3(v.pitch, Heist3D.yaw_of(Vector2.from_angle(v.yaw)), 0))
	t.origin = Heist3D.p3(p, Heist3D.EYE + y) + t.basis.x * x
	var down := 1.0 if v.actor.down > 0 else 0.0
	v.lie = move_toward(v.lie, down, get_process_delta_time() * (4.5 if down > 0.0 else 2.2))
	if v.lie > 0.0:      # flat on your back: the ceiling, from the floor
		var k := v.lie * v.lie * (3.0 - 2.0 * v.lie)
		t.origin.y = lerpf(t.origin.y, 0.28, k)
		if not Gfx.calm_fx:
			t.basis = t.basis * Basis.from_euler(Vector3(0.75 * k, 0, 0.3 * k))
	return t


const TP_PIVOT := 1.0       # m: orbit point (the small crew figure's face)
const TP_SHOULDER := 0.62   # m: over the right shoulder, so the crosshair isn't on your head
const TP_DIST := 2.2
const TP_RADIUS := 0.2      # camera "sphere" kept this far from walls (props hug walls within ~0.3 m)
# in a crawl duct (2 m wide, lid at DUCT_LID): low and wide over the shoulder, so you look
# past yourself down the duct instead of into your own back (see Heist3D._crew_fade)
const DUCT_LID := 1.29      # m: the duct's lid (Heist3D builds the crawl-space box from here up)
const TP_DUCT_PIVOT := 0.66
const TP_DUCT_SHOULDER := 0.72
const TP_DUCT_DIST := 1.7


## Over-the-shoulder camera. Collides with walls / closed doors / the ceiling: pulls in
## at once when blocked, eases back out at ~8/s so the distance never pops.
func _tp_xform(v: PlayerView, delta: float) -> Transform3D:
	var p := heist.render_pos(v.actor)
	var in_duct := level.crawl.has(Level.cell_of(p)) and v.actor.climb == 0
	v.duct = move_toward(v.duct, 1.0 if in_duct else 0.0, delta * 3.0)
	var k := v.duct * v.duct * (3.0 - 2.0 * v.duct)
	var t := Transform3D()
	var pitch := clampf(v.pitch, -1.1, 0.6)     # (first person looks further; its auto third-person view keeps this range)
	t.basis = Basis.from_euler(Vector3(pitch - 0.1 * (1.0 - k), Heist3D.yaw_of(Vector2.from_angle(v.yaw)), 0))
	var head := Heist3D.p3(p, lerpf(TP_PIVOT, TP_DUCT_PIVOT, k))
	var room := _cam_cast(head + t.basis.x * _cam_cast(head, t.basis.x, TP_SHOULDER), t.basis.z, TP_DIST)
	var tight := (1.0 - smoothstep(PlayerView.TP_TIGHT.x, PlayerView.TP_TIGHT.y, room)) * (1.0 - k)
	if level.rush and v.actor != null and v.actor.cop and v.actor.ice > 0:      # holding a thief: over his own head, not behind it
		var held: int = lives.find(v.actor)
		if lives.any(func(a): return a.grab_t > 0 and a.grab_cop == held):
			tight = 1.0
	v.tight = lerpf(v.tight, tight, 1.0 - exp(-7.0 * delta)) if delta > 0.0 else tight
	head.y += _cam_cast(head, Vector3.UP, PlayerView.TP_TIGHT_LIFT * v.tight)
	var side := _cam_cast(head, t.basis.x, lerpf(lerpf(TP_SHOULDER, PlayerView.TP_TIGHT_SHOULDER, v.tight), TP_DUCT_SHOULDER, k))
	var pivot := head + t.basis.x * side
	var want := _cam_cast(pivot, t.basis.z, lerpf(TP_DIST, TP_DUCT_DIST, k))
	if want < v.tp_dist:
		v.tp_dist = want
	else:
		v.tp_dist = lerpf(v.tp_dist, want, 1.0 - exp(-8.0 * delta))
	t.origin = pivot + t.basis.z * v.tp_dist
	return t


## How far a sphere of TP_RADIUS can travel from `from` along `dir` (up to `max_d`)
## before touching a wall, a closed door, the floor, the ceiling or a duct's lid (from
## inside the duct or from the room it opens onto). Uses the level grid.
func _cam_cast(from: Vector3, dir: Vector3, max_d: float) -> float:
	var r := TP_RADIUS / Heist3D.S
	var d := 0.0
	var props: bool = heist != null and not heist.in_prop(from)      # (your head already among them: walls only)
	while d < max_d:
		var nd := minf(d + 0.05, max_d)
		var q := from + dir * nd
		if props and heist.in_prop(q):
			return maxf(d, 0.0)
		if q.y > Heist3D.WALL_H - TP_RADIUS or q.y < TP_RADIUS:
			return maxf(d, 0.0)
		var c := Vector2(q.x, q.z) / Heist3D.S
		for o in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
			var cell := Level.cell_of(c + o)
			if level.blocks_sight(cell) or (q.y > DUCT_LID - TP_RADIUS and level.crawl.has(cell)):
				return maxf(d, 0.0)
		d = nd
	return max_d


const MAX_HFOV := 120.0     # deg: past this a flat projection smears the screen edges (fisheye look)


## Hor+ for any aspect: the vertical FOV is kept (Settings' FOV is horizontal at 16:9), so
## ultrawide sees more at the sides, not less at the top. On very wide screens (32:9) the
## horizontal FOV is capped at MAX_HFOV (or the player's own 16:9 value, if wider).
func _aspect_fov(vfov: float, v: PlayerView) -> float:
	var aspect := v.rect.size.x / maxf(v.rect.size.y, 1.0)
	var hmax := maxf(MAX_HFOV, GameSettings.horizontal_fov(vfov))
	return minf(vfov, rad_to_deg(2.0 * atan(tan(deg_to_rad(hmax) * 0.5) / aspect)))


func _update_cameras(delta: float) -> void:
	var now := Gfx.now()
	var target := _overhead_xform()
	var smooth := 3.0
	var beat := crew_beat_on()
	match state:
		State.TITLE:
			var c := heist.center3()
			var a := TITLE_WEB_ANGLE if heist.web_lite else now * 0.06     # web lite: a still shot (_title_still)
			target = Transform3D(Basis(), c + Vector3(cos(a) * 34.0, 22.0, sin(a) * 24.0)).looking_at(c, Vector3.UP)
			smooth = 2.0
			if title_scene.ready_to_show():
				target = title_scene.cam_xform(not heist.web_lite)
				smooth = 200.0     # (a cut into the room: a glide would fly through its walls)
		State.FAILED when beat:      # face height, 3/4 in front of the caught egg, a soft push-in
			var bt := maxf(beat_time(), 0.0)
			if spotted_actor and is_instance_valid(spotted_actor):
				target = _caught_frame(spotted_actor, bt)
			else:
				target = _crew_frame(null, 0.95 - 0.3 * smoothstep(1.6, 3.6, bt), 0.0, -0.25)
			smooth = 4.0
		State.WON when beat:         # the hero shot: low, drifting round the crew, easing in
			var bt := maxf(beat_time(), 0.0)
			target = _crew_frame(null, 1.12 - 0.12 * smoothstep(0.0, 4.0, bt), 0.35 * smoothstep(0.0, 4.0, bt) - 0.15, 0.0, false, true)
			smooth = 3.0
		State.FAILED:
			if spotted_actor and is_instance_valid(spotted_actor):
				var p := Heist3D.p3(heist.render_pos(spotted_actor), 1.2)
				var back := Vector3(-spotted_actor.facing.x, 0, -spotted_actor.facing.y)
				target = Transform3D(Basis(), p + back * 3.5 + Vector3(0, 3.0, 0)).looking_at(p, Vector3.UP)
				smooth = 5.0
		State.WON:
			var carrier: Actor = null
			for it in level.items:
				if it["kind"] == "loot" and it["carrier"] != null:
					carrier = it["carrier"]
			if carrier:
				var p := Heist3D.p3(carrier.position, 1.0)
				var a := now * 0.5
				target = Transform3D(Basis(), p + Vector3(cos(a) * 4.5, 2.6, sin(a) * 4.5)).looking_at(p, Vector3.UP)
	var playing := state == State.PLAYING
	var cut := beat and Ui.calm_motion and not _beat_cut     # Reduce motion: a cut, not a fly
	if cut:
		_beat_cut = true
	elif not beat:
		_beat_cut = false
	for v in views:
		if not v.active:
			continue
		title_scene.lens(v.cam)
		if cut:
			v.cam_xform = target
		if playing and v.actor:
			var ak := _auto_tp(v, delta)
			var fpx: Transform3D
			if third_person:
				fpx = _tp_xform(v, delta)
				var near := smoothstep(0.3, 0.7, v.tight)      # (half a hat, or nobody at all, was worse)
				if near > 0.0:
					fpx = fpx.interpolate_with(_fps_xform(v), near)
			elif ak > 0.0:     # first person, mid-action: blended out to the third-person camera
				fpx = _fps_xform(v).interpolate_with(_tp_xform(v, delta), ak)
			else:
				fpx = _fps_xform(v)
			v.cam.fov = _aspect_fov(fov - 6.0 * (1.0 if third_person else ak), v)
			if freeze_ticks > 0 and not level.rush:      # (the Rush has no map to fly in from: it went through the roof)
				var k := 1.0 - float(freeze_ticks) / FREEZE_TICKS
				k = k * k * (3.0 - 2.0 * k)
				v.cam.global_transform = v.cam_xform.interpolate_with(fpx, k)
			else:
				v.cam.global_transform = fpx
				v.cam_xform = fpx
		else:
			v.cam.fov = _aspect_fov(title_scene.fov() if state == State.TITLE and title_scene.visible else fov, v)
			v.cam_xform = v.cam_xform.interpolate_with(target, 1.0 - exp(-delta * smooth))
			v.cam.global_transform = v.cam_xform
		var since := now - fx_spotted_at
		v.cam.global_position += GameSettings.inst().camera_shake(since)     # Settings > Comfort > Screen shake
		var mask := ALL_LAYERS
		for p in L_ARMS:
			mask &= ~L_ARMS[p]
		if playing and v.actor:
			mask |= L_ARMS[v.player]
			if not third_person and v.auto_k <= 0.0:
				mask &= ~L_SELF[v.player]
			elif v.tp_dist < 0.4 or (third_person and v.tight > 0.6):
				mask &= ~L_SELF[v.player]    # camera right against you: hide (it dithers out from ~1.75 m, Heist3D.SELF_FADE)
		v.cam.cull_mask = mask
	for v in views:
		if not (playing and v.active and v.actor):
			_auto_reset(v)


var _beat_cut := false


## First person can't see its own body: while this player emotes or does a timed / held
## action (E held at a device, drilling, picking a lock) the camera blends out to the
## third-person view, and back once it ends, only if first person was the view. Presentation
## only: reads the actor, never writes the sim or the View setting; a V press mid-action wins
## until the action ends (PlayerView.auto_veto). Returns the eased 0..1 blend.
const AUTO_TP_HOLD := 0.3     # s a held action must last before the camera leaves (a tap never does)
const AUTO_TP_BACK := 0.35    # s after it ends before the camera comes back
const AUTO_TP_BLEND := 0.4    # s for the blend each way


func _auto_tp(v: PlayerView, delta: float) -> float:
	var a := v.actor
	var emote := v.emote_left > 0.0
	v.emote_left = maxf(0.0, v.emote_left - delta)
	# (at a mirror the view stays your own: from behind, your back hid the mirror and its beam)
	var at_mirror: bool = a.use_held and level.dev != null and level.dev.mirrors.any(
		func(m): return a.position.distance_to(Level.center(m["cell"])) < 1.7 * Level.TILE)
	var held := not at_mirror and not level.rush and not a.cuffed and a.climb == 0 and (a.drill_t > 0 or (v == local_view() and lockpick != null)
		or (a.use_held and a.held == null and not a.walking and level.crate_of(a) == null))
	if emote or held:
		v.auto_run += delta
		v.auto_off = 0.0
	elif v.auto_run > 0.0 or v.auto_off > 0.0:
		v.auto_off += delta
		if v.auto_off >= AUTO_TP_BACK or v.auto_raw <= 0.0:
			v.auto_run = 0.0
			v.auto_off = 0.0
			v.auto_veto = false      # the action is over: the next one blends out again
	var want := (emote or (held and v.auto_run >= AUTO_TP_HOLD) or (v.auto_run > 0.0 and v.auto_raw > 0.0)) \
		and not third_person and not v.auto_veto and not v.actor.cuffed
	if Ui.calm_motion:
		v.auto_raw = 1.0 if want else 0.0     # Reduce motion: a cut, not a fly
	else:
		v.auto_raw = move_toward(v.auto_raw, 1.0 if want else 0.0, delta / AUTO_TP_BLEND)
	if third_person:
		v.auto_raw = 0.0
	v.auto_k = smoothstep(0.0, 1.0, v.auto_raw)
	return v.auto_k


func _auto_reset(v: PlayerView) -> void:
	v.auto_raw = 0.0
	v.auto_k = 0.0
	v.auto_run = 0.0
	v.auto_off = 0.0
	v.auto_veto = false
	if state != State.PLAYING:
		v.emote_left = 0.0


## The crew-framing shot: in front of the local player (or `who`, the one caught), at face
## height, pulled back to fit the live crew standing near them. Render-only.
## The caught scene's camera: at about face height, a touch below the eyes, in front of the
## caught egg at three-quarters, on the far side from the nearest guard so the guard (and
## the bag dropped at the egg's side) stay in shot behind it. The egg turns to face this
## spot (Heist3D._end_scene reads caught_eye). Pushes in from 2.7 m to 1.9 m. Never inside
## a wall: the first clear angle wins.
var caught_eye = null


func _caught_frame(me: Actor, bt: float) -> Transform3D:
	var c := heist.render_pos(me)
	var away := Vector2(me.facing.x, me.facing.y)
	var bd := 12.0 * Level.TILE
	for g in level.guards:
		var dd: float = (g["pos"] as Vector2).distance_to(me.position)
		if dd < bd and dd > 4.0:
			bd = dd
			away = me.position - (g["pos"] as Vector2)      # the camera looks towards the guard
	if away.length() < 0.1:
		away = Vector2(0, 1)
	away = away.normalized()
	var d := lerpf(2.7, 1.9, smoothstep(0.4, 3.4, bt))
	var best := away.rotated(0.55)
	var best_k := -1.0
	for turn in [0.55, -0.55, 0.85, -0.85, 0.25, -0.25, 1.2, -1.2, 0.0, 1.7, -1.7]:
		var dir := away.rotated(turn)
		var k := 1.0
		for step in range(1, 9):
			var q: Vector2 = c + dir * (d / Heist3D.S) * step / 8.0
			if level.blocks_sight(Vector2i(floori(q.x / Level.TILE), floori(q.y / Level.TILE))):
				k = (step - 1) / 8.0
				break
		var seg := dir * (d / Heist3D.S)
		for o in lives:      # a crewmate standing in the shot: try another angle
			if o == me:
				continue
			var rel: Vector2 = heist.render_pos(o) - c
			var along := clampf(rel.dot(dir), 0.0, seg.length())
			if along > 6.0 and rel.distance_to(dir * along) < 15.0:
				k = minf(k, 0.6)
		if k > best_k + 0.01:
			best_k = k
			best = dir
		if k >= 1.0:
			break
	d *= clampf(best_k, 0.45, 1.0) if best_k < 0.6 or best_k >= 1.0 else 1.0
	var p := Heist3D.p3(c, 0.0)
	var eye := p + Vector3(best.x, 0, best.y) * d + Vector3(0, 0.62, 0)
	caught_eye = eye
	return Transform3D(Basis(), eye).looking_at(p + Vector3(0, 0.7, 0), Vector3.UP)


## `hero`: at face height and only as far off as the whole crew needs to fit (hero_dist).
func _crew_frame(who: Actor, dist_k := 1.0, orbit := 0.0, lift := 0.0, solo := false, hero := false) -> Transform3D:
	var me: Actor = who if who != null else (local_view().actor if local_view() != null else null)
	if me == null:
		return _overhead_xform()
	var c := heist.render_pos(me)
	var n := 1
	var spread := 0.0
	for a in lives:
		if a != me and a.position.distance_to(me.position) < 5.0 * Level.TILE and not solo:
			c += heist.render_pos(a)
			n += 1
	c /= n
	for a in lives:
		if a.position.distance_to(me.position) < 5.0 * Level.TILE and not solo:
			spread = maxf(spread, heist.render_pos(a).distance_to(c))
	var f := Vector2(me.facing.x, me.facing.y)
	if f.length() < 0.1:
		f = Vector2(0, 1)
	f = f.normalized()
	if hero and heist.huddle_dir != Vector2.ZERO:
		f = heist.huddle_dir
	var d := 2.7 + spread * Heist3D.S * 1.5
	if hero:
		var cam := local_view().cam
		var win := cam.get_viewport().get_visible_rect().size
		d = hero_dist(spread * Heist3D.S, cam.fov, win.x / maxf(win.y, 1.0))
	# in front of them if the room allows, else the nearest clear side (never inside a wall)
	var best := f
	var best_k := -1.0
	for turn in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, PI]:
		var dir := f.rotated(turn)
		var k := 1.0
		for step in range(1, 9):
			var q: Vector2 = c + dir * (d / Heist3D.S) * step / 8.0
			if level.blocks_sight(Vector2i(floori(q.x / Level.TILE), floori(q.y / Level.TILE))):
				k = (step - 1) / 8.0
				break
		if k > best_k + 0.01:
			best_k = k
			best = dir
		if k >= 1.0:
			break
	d *= clampf(best_k, 0.45, 1.0) * dist_k
	if orbit != 0.0 and best_k >= 1.0:
		best = best.rotated(orbit)
	var p := Heist3D.p3(c, 0.75)
	if hero:      # low, looking a touch down past the crew's feet: the haul's card sits under them
		var low := p + Vector3(best.x, 0, best.y) * d + Vector3(0, 0.12 + d * 0.06 + lift, 0)
		return Transform3D(Basis(), low).looking_at(p - Vector3(0, 0.2, 0), Vector3.UP)
	var eye := p + Vector3(best.x, 0, best.y) * d + Vector3(0, 1.05 + d * 0.15 + lift, 0)
	return Transform3D(Basis(), eye).looking_at(p, Vector3.UP)


## How far the win's camera stands from the middle of a crew `spread` m wide (the farthest egg's
## distance from it): every egg inside the picture whichever way the row runs, never closer than
## a lone egg looks good at.
static func hero_dist(spread: float, vfov: float, aspect: float) -> float:
	var side := tan(deg_to_rad(vfov) * 0.5) * aspect
	return maxf(2.1, maxf(spread + 1.5, (spread + 0.75) / side + 0.4))


const FP_MITT_SCALE := 0.36    # the figure's mitten, shrunk to sit ~0.4 m from the eye
const FP_BELLY_SCALE := 0.62


## First-person view of your own figure: the crew's two floating round mittens (no arms)
## beside a hint of the round striped belly along the bottom edge. Same hop / squash
## language as the third-person animation, synced to the footsteps (v.bob).
## First-person mitt reactions, per local view: {held, alert, scd, grab, spot, shove} (render only).
var _fp_fx := {}


static func _fp_bump(x: float, d: float) -> float:
	return sin(x / d * PI) if x > 0.0 and x < d else 0.0


func _update_fp_arms(v: PlayerView) -> void:
	var show := state == State.PLAYING and v.actor != null and v.active and (not third_person or v.tight > 0.69) and not v.actor.cuffed \
		and v.auto_k < 0.12     # (blending out to third person: the body takes over from the mitts)
	v.arms.visible = show
	if not show:
		return
	var col: Color = Gfx.PLAYER[v.player]
	if v.arms_built and v.arms_cop != v.actor.cop:      # (the sides swapped: other sleeves)
		for n in v.arms.get_children():
			v.arms.remove_child(n)
			n.queue_free()
		v.arms_built = false
	v.arms_cop = v.actor.cop
	if not v.arms_built:
		for side: float in [-1.0, 1.0]:
			var m := Cute.fp_mitt(col, side, Cosmetics.look_of(v.player))   # the wardrobe's mitts in first person too
			m.name = "L" if side < 0 else "R"
			m.scale = Vector3.ONE * FP_MITT_SCALE
			v.arms.add_child(m)
			var arm := Loaf.fp_arm(col, Cosmetics.look_of(v.player)) if not v.actor.cop else Loaf.fp_arm(Color(0.16, 0.24, 0.46), {"body": "officer"})
			arm.name = "armL" if side < 0 else "armR"
			v.arms.add_child(arm)
		var belly := Cute.fp_belly(col, Cosmetics.look_of(v.player))
		belly.name = "belly"
		belly.scale = Vector3(1.5, 0.75, 1.0) * FP_BELLY_SCALE   # a broad, low curve
		v.arms.add_child(belly)
		# a soft fill that lights only your own mittens / held item, so they read in dark rooms
		var fill := OmniLight3D.new()
		fill.name = "fill"
		fill.position = Vector3(0.0, 0.15, 0.25)
		fill.omni_range = 1.5
		fill.light_energy = 0.5
		fill.light_cull_mask = L_ARMS[v.player]
		fill.shadow_enabled = false
		v.arms.add_child(fill)
		Heist3D.set_layers(v.arms, L_ARMS[v.player])
		for mi in v.arms.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v.arms_built = true
	var now := Gfx.now()
	var dt := get_process_delta_time()
	var picking := lockpick != null and v == local_view()
	var kind: String = v.actor.held["kind"] if v.actor.held != null else ""
	var gripping: bool = v.actor.use_held and kind == "" and not picking
	# a gadget in the right mitten (aiming, or just used: gadgets3d.fp_item)
	var gad: Dictionary = prog.gadgets_fx.fp_item(v) if kind == "" and not picking and prog != null \
		and prog.get("gadgets_fx") != null else {}
	# Reduce motion (Settings): the walk bob and the reactions are much smaller
	var calm := 0.3 if Ui.calm_motion else 1.0
	var walk := clampf(v.bob_amp, 0.0, 1.0) * calm
	var s := absf(sin(v.bob))                     # 0 at a footfall .. 1 at the top of a hop
	# reactions the figure has in third person, in first person too (render only: read off
	# the actor): a squish on a grab, a flinch when spotted, both mittens lunge on a shove
	var a0: Actor = v.actor
	var fx: Dictionary = _fp_fx.get(v, {})
	if fx.is_empty():
		if _fp_fx.size() > 8:
			_fp_fx.clear()            # views are rebuilt per heist: drop the stale ones
		fx = {"held": a0.held != null, "alert": true, "scd": a0.shove_cd, "grab": -9.0, "spot": -9.0, "shove": -9.0}
		_fp_fx[v] = fx
	var spotted := a0.alert and not a0.cuffed
	if a0.held != null and not fx["held"]:
		fx["grab"] = now
	if spotted and not fx["alert"]:
		fx["spot"] = now
	if a0.shove_cd > int(fx["scd"]) and a0.held == null:
		fx["shove"] = now
	fx["held"] = a0.held != null
	fx["alert"] = spotted
	fx["scd"] = a0.shove_cd
	# your own emote in first person: a mitts gesture (the body is never in view)
	var em: String = fx.get("em", "")
	var ex := now - float(fx.get("em_t", -99.0))
	var edur: float = Cute.EMOTES.get(em, 0.0)
	var ek := 0.0
	if ex < edur and not picking and kind == "":
		ek = smoothstep(0.0, 0.12, ex) * (1.0 - smoothstep(edur - 0.25, edur, ex)) * (0.5 if Ui.calm_motion else 1.0)
	var grab_k := _fp_bump(now - float(fx["grab"]), 0.3) * calm
	var spot_k := _fp_bump(now - float(fx["spot"]), 0.45) * calm
	var shove_k := _fp_bump(now - float(fx["shove"]) - 0.04, 0.3) * calm
	var land := pow(1.0 - s, 6.0) * walk          # squash right at touchdown
	var breathe := sin(now * 2.2) * (1.0 - walk)
	# use: a quick squash (first third) then a reach toward the crosshair, 0.34 s
	var use_t := (now - v.use_at) / 0.34
	var squash_k := 0.0
	var reach_k := 0.0
	if use_t >= 0.0 and use_t < 1.0 and now - v.throw_at > 0.5:
		squash_k = sin(clampf(use_t / 0.3, 0.0, 1.0) * PI)
		reach_k = sin(clampf((use_t - 0.2) / 0.8, 0.0, 1.0) * PI)
	# throw: wind-up (back and up) then a toss forward, 0.5 s
	var thr_t := (now - v.throw_at) / 0.5
	var wind_k := 0.0
	var toss_k := 0.0
	if thr_t >= 0.0 and thr_t < 1.0:
		wind_k = smoothstep(0.0, 0.25, thr_t) * (1.0 - smoothstep(0.25, 0.4, thr_t))
		toss_k = smoothstep(0.25, 0.42, thr_t) * (1.0 - smoothstep(0.55, 1.0, thr_t))
	# The arms hang at your sides, out of sight, while you walk. They come up when they do
	# something, and are gone again a moment after.
	var aiming: bool = a0.cop and a0.wind > 0
	if picking or kind != "" or not gad.is_empty() or gripping or aiming or use_t >= 0.0 and use_t < 1.0 or thr_t >= 0.0 and thr_t < 1.0 \
			or grab_k + spot_k + shove_k > 0.0 or ek > 0.0 or a0.cop and a0.ice > 0:
		fx["busy"] = now
	fx["up"] = move_toward(float(fx.get("up", 0.0)), 1.0 if now - float(fx.get("busy", -9.0)) < 0.25 else 0.0, dt * 7.0)
	for side: float in [-1.0, 1.0]:
		var m: Node3D = v.arms.get_node("L" if side < 0 else "R")
		var right := side > 0.0
		# ready: upright, near the middle, palms turned in, as when they carry something
		var pos := Vector3(0.14 * side, -0.16, -0.45)
		var rot := Vector3(-0.1, 0.85 * side, 0.1 * side)
		var sq := Vector3.ONE
		if picking:
			pos = Vector3(0.07, -0.15, -0.4) if right else Vector3(-0.1, -0.17, -0.41)
			rot = Vector3(-0.3, 0.6 * side, -0.15 * side)
			pos += Vector3(sin(now * 7.0) * 0.003, sin(now * 11.0 + side) * 0.003, 0) * (1.0 if right else 0.4)
		elif kind == "loot":
			pos = Vector3(0.125 * side, -0.185, -0.47)    # both mittens hug the sack, low
			rot = Vector3(-0.1, 0.9 * side, 0.1 * side)
			sq = Vector3(1.06, 0.94, 1.0)
		elif kind != "":
			var wide := 0.085 if kind == "gold" else 0.07
			pos = Vector3(wide * side, -0.175, -0.43)      # both mittens hold it in front, low
			rot = Vector3(-0.1, 0.9 * side, 0.1 * side)
			sq = Vector3(1.05, 0.95, 1.0)
		elif not gad.is_empty() and right:
			# presenting the gadget, winding back a little as an aimed throw charges
			var ak: float = gad["aim"]
			pos = Vector3(0.17, -0.15, -0.4) + Vector3(0.015, 0.035, 0.05) * ak
			rot = Vector3(-0.3 + 0.35 * ak, 0.35, -0.12)
		elif gripping:
			# hold E (wheel spoke, dual key, leg-up): both mittens clamp forward, straining
			pos = Vector3(0.11 * side, -0.13, -0.46)
			rot = Vector3(-0.6, 0.7 * side, -0.1 * side)
			sq = Vector3(1.1, 0.88, 1.08)
			pos.x -= 0.006 * side * (0.5 + 0.5 * sin(now * 18.0))
		elif a0.cop and a0.ice > 0:      # holding on to a thief
			pos = Vector3(0.14 * side, -0.1, -0.46)
			rot = Vector3(-0.3, 0.8 * side, 0.0)
		elif aiming and right:            # the freeze shot: the right mitt out in front
			pos = Vector3(0.1, -0.1, -0.5)
			rot = Vector3(-0.5, 0.25, -0.1)
		# walk: a hop-bob in sync with the footsteps, opposite-phase swing (as on the figure)
		pos.y += (0.016 * s - 0.012 * land) * walk
		if kind == "" and not picking and not gripping:
			pos.z += sin(v.bob) * 0.03 * walk * side
			rot.x += sin(v.bob) * 0.15 * walk * side
		var sy := 1.0 + 0.06 * s * walk - 0.14 * land
		sq *= Vector3(1.0 / sqrt(sy), sy, 1.0 / sqrt(sy))
		# idle: a gentle float and breathe
		pos.y += 0.006 * sin(now * 2.2 + side * 1.3) * (1.0 - walk)
		pos.x += 0.002 * sin(now * 0.9 + side)
		sq *= Vector3(1.0 - 0.015 * breathe, 1.0 + 0.025 * breathe, 1.0)
		if right or kind != "" or gripping:
			# use: squash, then reach toward the crosshair (the off mitten helps a little)
			var w := 1.0 if right else 0.35
			sq *= Vector3(1.0 + 0.22 * squash_k * w, 1.0 - 0.25 * squash_k * w, 1.0 + 0.1 * squash_k * w)
			pos += Vector3(-pos.x * 0.55, 0.09 - (pos.y + 0.2) * 0.3, -0.1) * reach_k * w
			rot.x -= 0.45 * reach_k * w
			sq *= Vector3(1.0 - 0.08 * reach_k * w, 1.0, 1.0 + 0.18 * reach_k * w)
		if right:
			pos += Vector3(0.03, 0.06, 0.025) * wind_k + Vector3(-0.1, 0.06, -0.14) * toss_k
			rot.x += 0.5 * wind_k - 0.8 * toss_k
		else:
			pos += Vector3(-0.01, 0.0, 0.03) * wind_k + Vector3(0.02, 0.02, -0.04) * toss_k
		sq *= Vector3(1.0 + 0.25 * grab_k, 1.0 - 0.28 * grab_k, 1.0 + 0.12 * grab_k)
		pos += Vector3(-0.05 * side, 0.08, 0.05) * spot_k             # flinch: up, in and back
		rot.z += 0.35 * side * spot_k
		pos += Vector3(-pos.x * 0.45, 0.03, -0.15) * shove_k          # both mittens lunge
		sq *= Vector3(1.0, 1.0, 1.0 + 0.2 * shove_k)
		# never wander off: keep each mitten in its corner of the lower screen
		pos.x = clampf(pos.x * side, -0.02, 0.3) * side
		pos.y = clampf(pos.y, -0.27, -0.05)
		pos.z = clampf(pos.z, -0.6, -0.33)
		if ek > 0.0:
			var g := _fp_emote_pose(em, ex, side, now)
			pos = pos.lerp(g[0], ek)
			rot = rot.lerp(g[1], ek)
			sq = sq.lerp(g[2], ek)
		# nothing to do: out of sight, below the screen (one hand is enough to use, throw or aim)
		var both := kind != "" or picking or gripping or ek > 0.0 or grab_k + spot_k + shove_k > 0.0 or a0.cop and a0.ice > 0
		pos.y -= 0.26 * (1.0 - float(fx["up"]) * (1.0 if right or both else 0.0))
		var k := 1.0 - exp(-dt * 16.0)
		if not m.visible:
			m.position = pos + Vector3(0, -0.12, 0.04)  # float up from below
			m.rotation = rot
		m.visible = true
		m.position = m.position.lerp(pos, k)
		m.rotation = m.rotation.lerp(rot, k)
		var sqn: Node3D = m.get_node("squash")
		sqn.scale = sqn.scale.lerp(sq, minf(1.0, dt * 30.0))
		m.get_node("squash/pick").visible = picking and right
		Loaf.pose_fp_arm(v.arms.get_node("armL" if side < 0 else "armR"), m, side)
	# belly: just the top of the curve along the bottom edge (~6% of the screen height at
	# any field of view, ~8% looking down), centred under the camera so it turns with you
	var belly: Node3D = v.arms.get_node("belly")
	var bsy := 1.0 + 0.04 * s * walk - 0.08 * land + 0.012 * breathe
	var half_fov := tan(deg_to_rad(v.cam.fov) * 0.5)
	var body := Vector3(0.0, -0.485 - (0.88 * half_fov - 0.5435) / 1.8 - 0.012 * land, -0.42)
	var tilt := clampf(v.pitch, -0.35, 0.35) * 0.1     # a touch more belly when looking down
	body.y += 0.05 - 0.21 * (1.0 - smoothstep(0.3, 0.75, -v.pitch))      # your own body: only when you look down
	belly.position = Basis(Vector3.RIGHT, -tilt) * body
	belly.rotation = Vector3(-tilt, 0.0, sin(v.bob) * 0.05 * walk)
	belly.get_node("squash").scale = Vector3(1.0 / sqrt(bsy), bsy, 1.0 / sqrt(bsy))


## First-person mitts for your own emote: [position, rotation, squash] for one mitten.
func _fp_emote_pose(em: String, ex: float, side: float, now: float) -> Array:
	var right := side > 0.0
	match em:
		"party":       # both mitts thrown up, shaking (the confetti is in the world around you)
			return [Vector3(0.2 * side, 0.02 + 0.015 * sin(now * 26.0 + side), -0.45), Vector3(0.4, 0.3 * side, -0.4 * side), Vector3.ONE * 1.1]
		"twirl":       # the view stays put; the mitts sweep round as if spinning
			var a := ex * TAU * 1.6 + (0.0 if right else PI)
			return [Vector3(0.16 * cos(a), -0.12 + 0.05 * sin(a), -0.42), Vector3(-0.1, 0.5 * side, a * 0.2), Vector3.ONE]
		"flex":        # mitts up at the sides, pumping in turn
			var pump := maxf(0.0, sin(ex * 7.0 + (0.0 if right else PI)))
			return [Vector3(0.27 * side, -0.06 + 0.035 * pump, -0.37), Vector3(0.3, 0.6 * side, -0.6 * side), Vector3.ONE * (1.2 + 0.15 * pump)]
		"slide":       # low, smug, swinging
			return [Vector3(0.2 * side, -0.18 + 0.015 * sin(ex * 9.0 + side), -0.42 + 0.03 * sin(ex * 9.0 + side)), Vector3(-0.3, 0.6 * side, -0.35 * side), Vector3.ONE]
		"faint":       # the mitts flop down and wobble, a woozy sway
			var w := sin(now * 5.0 + side) * 0.03
			return [Vector3(0.22 * side + w, -0.2 + 0.5 * w * side, -0.42), Vector3(0.5, 0.3 * side, (0.7 + 3.0 * w) * side), Vector3(1.0, 0.9, 1.0)]
		"roll":        # tuck in, then a ta-da
			var out := smoothstep(0.85, 1.0, ex)
			return [Vector3((0.08 + 0.16 * out) * side, -0.16 + 0.1 * out, -0.38), Vector3(-0.2, 0.8 * side, 0.0), Vector3.ONE]
		"sideeye":     # mitts together in front, fingertips tapping: scheming
			return [Vector3(0.045 * side, -0.15 + 0.008 * absf(sin(now * 9.0 + side)), -0.44), Vector3(-0.2, 1.1 * side, 0.1 * side), Vector3.ONE]
		"bonk":        # the right mitt up, then down in front; the left stays put
			if right:
				var up := Cute._bump(ex, 0.34)
				var down := Cute._bump(ex - 0.28, 0.5)
				return [Vector3(0.15, -0.1 + 0.14 * up - 0.02 * down, -0.42 - 0.12 * down), Vector3(0.6 * up - 0.7 * down, 0.4, -0.2), Vector3.ONE * (1.0 + 0.3 * down)]
	return [Vector3(0.25 * side, -0.15, -0.42), Vector3(-0.15, 0.5 * side, -0.2 * side), Vector3.ONE]


func _update_held_view(v: PlayerView) -> void:
	var kind := ""
	var thr_t := (Gfx.now() - v.throw_at) / 0.5
	if state == State.PLAYING and v.actor and not third_person and v.auto_k < 0.12:
		if v.actor.held != null:
			kind = v.actor.held["kind"]
		elif thr_t >= 0.0 and thr_t < 0.3:
			kind = v.throw_kind                 # keep it in the mittens through the wind-up
	var gad: Dictionary = {}
	if kind == "" and state == State.PLAYING and v.actor and not third_person and v.auto_k < 0.12 and prog != null and prog.get("gadgets_fx") != null:
		gad = prog.gadgets_fx.fp_item(v)
		if not gad.is_empty():
			kind = "g:%s:%s" % [gad["id"], "dim" if gad["dim"] else ""]
	if kind != v.held_kind:
		for c in v.held.get_children():
			c.free()
		if kind.begins_with("g:"):
			# the gadget model, plus a soft halo that brightens as an aimed throw charges
			var gm := GadgetModels.node(gad["id"])
			if gad["dim"]:
				gm.material_overlay = GadgetModels.dim_mat()
			v.held.add_child(gm)
			var halo := MeshInstance3D.new()   # sparkles orbiting the gadget while an aimed throw charges
			halo.name = "halo"
			halo.mesh = GadgetModels.burst_mesh(GadgetModels.density(14))
			halo.material_override = GadgetModels.fx_mat("burst")
			halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var hc := GadgetModels.accent(gad["id"])
			for kv in [["tint", hc], ["core", hc.lerp(Color.WHITE, 0.7)], ["mode", 1.0], ["speed", 0.14], ["size", 0.012],
					["looped", 1.0], ["spread", 1.0], ["energy", 2.5]]:
				halo.set_instance_shader_parameter(kv[0], kv[1])
			halo.position = Vector3(0, 0.07, 0)
			v.held.add_child(halo)
			Heist3D.set_layers(v.held, L_ARMS[v.player])
		elif kind != "":
			var n := heist._make_item(kind)
			n.scale = Vector3.ONE * {"gold": 0.26, "loot": 0.25}.get(kind, 0.45)
			for l in n.find_children("*", "Light3D", true, false):
				l.free()                        # its sparkle light would flare your mittens up close
			v.held.add_child(n)
			Heist3D.set_layers(n, L_ARMS[v.player])
		v.held_kind = kind
	if kind.begins_with("g:"):
		# ride in the right mitten
		var r: Node3D = v.arms.get_node("R") if v.arms.has_node("R") else null
		var base := r.position if r else Vector3(0.17, -0.15, -0.4)
		v.held.position = base + Vector3(-0.03, 0.02, -0.03)
		v.held.rotation = Vector3(0.25, 0.6 + sin(Gfx.now() * 1.3) * 0.05, 0.1)
		v.held.scale = gad["pop"] * FP_GADGET_K
		var halo: MeshInstance3D = v.held.get_node_or_null("halo")
		if halo:
			var ak: float = gad["aim"]
			halo.set_instance_shader_parameter("tint", Color(GadgetModels.accent(gad["id"]), 0.3 + 0.7 * ak))
			halo.set_instance_shader_parameter("age", Gfx.now() * (0.8 + 1.2 * ak))
			halo.visible = ak > 0.0
		return
	v.held.scale = Vector3.ONE
	if kind != "":
		var s := absf(sin(v.bob))
		var walk := clampf(v.bob_amp, 0.0, 1.0)
		var low := -0.19 if kind == "loot" else -0.18
		v.held.position = Vector3(0.0, low + (0.016 * s - 0.012 * pow(1.0 - s, 6.0)) * walk, -0.49 if kind == "loot" else -0.44)
		v.held.rotation = Vector3(0.15, 0.5 + sin(Gfx.now()) * 0.04, 0)
		if v.actor.held == null and thr_t < 0.3 and v.arms.has_node("R"):
			# wind-up: the item rides back and up in the throwing mitten
			var wk := smoothstep(0.0, 0.25, thr_t)
			var r: Vector3 = v.arms.get_node("R").position + Vector3(-0.045, 0.01, -0.02)
			v.held.position = v.held.position.lerp(r, wk)


func interact_prompt(v: PlayerView) -> String:
	if state != State.PLAYING or v.actor == null:
		return ""
	return level.interact_preview(v.actor)


## Where this player should head next: the loot, or the exit once someone has it.
## Per viewer, render only (never read by the sim). The loot marker and compass diamond
## appear once someone (live or ghost) has seen the loot; until then: "Find the vault",
## no direction. With the loot it points at the nearest exit the crew knows about.
func objective(v: PlayerView) -> Dictionary:
	if level.rush:
		if v.actor != null and rush_ui.lesson == 0 and not Rush.loaded(v.actor):      # (the first lesson: the way to some loot)
			var best = null
			for it in level.items:
				if not it["gone"] and it["carrier"] == null and it["kind"] in ["gem", "gold"] and level._reach(v.actor.position, it["pos"]) \
						and (best == null or v.actor.position.distance_to(it["pos"]) < v.actor.position.distance_to(best["pos"])):
					best = it
			if best != null:
				return {"pos": Heist3D.p3(best["pos"], 0.9), "p2": best["pos"], "label": "Loot", "col": Gfx.GOLD}
		if v.actor != null and not v.actor.cop and not v.actor.jailed and not Rush.loaded(v.actor) and RushHeist.on(level) and not RushHeist.vault_open(level) \
				and not RushHeist.at_drill(level, v.actor):      # (empty hands in a heist: where the big loot is)
			var dr := RushHeist.drill_at(level)
			return {"pos": Heist3D.p3(dr, 1.4), "p2": dr, "label": "Great hall" if RushStatue.on(level) else "Vault", "col": Gfx.GOLD}
		if v.actor == null or not Rush.loaded(v.actor) or v.actor.ice > 0:
			return {}
		if v.actor.held != null and v.actor.held["kind"] == "key":      # (a key: the nearest locked room)
			var near := Vector2i(-1, -1)
			for lk in level.locks:
				if not lk["open"] and (near.x < 0 or Level.center(lk["cell"]).distance_to(v.actor.position) < Level.center(near).distance_to(v.actor.position)):
					near = lk["cell"]
			if near.x >= 0:
				return {"pos": Heist3D.p3(Level.center(near), 1.4), "p2": Level.center(near), "label": "Locked room", "col": Gfx.GOLD}
		var soon: Array = rush_ui.holds().filter(func(h): return tick > h[1] - 600 and tick < h[2] - 60).map(func(h): return h[3])
		var van := Rush.nearest_exit(level, v.actor.position, soon)
		return {"pos": Heist3D.p3(van, 1.4), "p2": van, "label": "Van" if van.x < level.w * 16.0 else "Back door", "col": Gfx.GOOD}
	for it in level.items:
		if it["kind"] != "loot" or it["gone"]:
			continue
		if it["carrier"] == null:
			var job := _vault_job(v)
			if not job.is_empty():
				return job
			if fog != null and not fog.is_seen(Level.cell_of(it["pos"])):
				# (its door is known and open: go in, don't go looking)
				var vc := VaultEntry.cell(level)
				if vc != VaultEntry.NONE and VaultEntry.known(fog, vc) and VaultEntry.is_open(level) and not level.secrets.has(vc):
					return {"pos": Heist3D.p3(Level.center(vc), 1.4), "p2": Level.center(vc), "label": "Vault: go in", "col": Gfx.GOLD}
				return {"label": "Find the vault", "col": Gfx.GOLD, "search": true}
			return {"pos": Heist3D.p3(it["pos"], 1.0), "p2": it["pos"], "label": "Crack the safe" if it["locked"] else "Loot", "col": Gfx.GOLD}
		var from: Vector2 = v.actor.position if v.actor != null else it["carrier"].position
		var c := Vector2.INF
		for e in level.exit_cells:
			if fog != null and not fog.is_seen(e):
				continue
			if c == Vector2.INF or Level.center(e).distance_to(from) < c.distance_to(from):
				c = Level.center(e)
		if c == Vector2.INF:
			c = Level.center(level.exit_cells[0])
		var mine: bool = it["carrier"] == v.actor
		return {"pos": Heist3D.p3(c, 1.4), "p2": c, "label": "Exit" if mine else "Exit with the loot", "col": Gfx.GOOD}
	return {}


## The vault door has been seen and is shut: the job is to open it. "chip" says how and how far
## along it is; the marker stands on the nearest thing still to use that someone has seen.
## {} while a training tip already points the way.
func _vault_job(v: PlayerView) -> Dictionary:
	if state != State.PLAYING or not Onboarding.tutorial_beat(self).is_empty():
		return {}
	if v.actor == null:
		return {}
	var go := VaultEntry.timed(level, fog, v.actor.cell())
	if not go.is_empty():      # a door on a timer stands open: how long it still does
		var gp := Level.center(go["cell"])
		var gs := "The door is open for %d s: go!" % int(go["s"])
		if int(go["walk"]) > int(go["s"]) * 6 + 4:      # (76 m in 3 s: nobody makes that)
			gs = "The door is open for %d s, too far for you. " % int(go["s"]) + ("The others can go through" if lives.size() > 1
				else "Keep pressing, then %s: your echo opens it next loop" % GameSettings.inst().hint("p1_done"))
			return {"label": gs, "chip": gs, "col": Gfx.GOLD, "search": true}
		return {"label": "Door", "chip": gs, "col": Gfx.GOOD, "pos": Heist3D.p3(gp, 1.4), "p2": gp}
	if VaultEntry.holding(level, fog, v.actor) and VaultEntry.echo_eta(level, recordings, v.actor.cell()) < 0:
		# on the plate the goal jumped to "Find the vault", and people stepped off it again
		var hs := "You hold the door open. Press %s: your echo will stand here next loop" % GameSettings.inst().hint("p1_done")
		if lives.size() > 1:
			hs = "You hold the door open for the others"
		return {"label": hs, "chip": hs, "col": Gfx.GOOD, "search": true}
	var door := VaultEntry.gate(level, fog, v.actor.cell())
	if door == VaultEntry.NONE:
		return {}
	var st := VaultEntry.status(level, door)
	if st.is_empty():
		return {}
	var chip := ("Open the vault:  " if door == VaultEntry.cell(level) else "Open the door:  ") + String(st["rule"]) + ("  ·  %d of %d" % [st["on"], st["need"]] if int(st["need"]) > 1 else "")
	var help := VaultEntry.help(level, recordings, st)
	var targets: Array = st["next"]["left"]
	var what := String(st["next"]["name"])
	if not help.is_empty():      # what the echoes do on their own
		chip = ("Vault:  " if door == VaultEntry.cell(level) else "Door:  ") + Ui.cap(String(help["short"]))
		targets = help["free"]
		what = String(help.get("name", what))
		if help["wait"]:
			var dp := Level.center(door)
			return {"label": "Wait here", "chip": chip, "col": Gfx.GOOD, "pos": Heist3D.p3(dp, 1.4), "p2": dp}
	if int(st["left_s"]) > 0:
		chip += "  ·  %d s left" % st["left_s"]
	if st["digits"] != "":
		chip += "  ·  " + String(st["digits"])
	var out := {"label": chip, "chip": chip, "col": Gfx.GOLD, "search": true}
	var from: Vector2 = v.actor.position if v.actor != null else Level.center(st["cell"])
	var best := Vector2i(-1, -1)
	for c in targets:
		if VaultEntry.known(fog, c) and (best.x < 0 or Level.center(c).distance_to(from) < Level.center(best).distance_to(from)):
			best = c
	if best.x >= 0:
		out["label"] = what
		var at2 := VaultEntry.face(level, best, from)
		out["pos"] = Heist3D.p3(at2, 1.95)      # (over it: on a wall switch it hid the switch)
		out["p2"] = at2
	else:      # not found yet: at least which way to look
		var wind := VaultEntry.bearing(level, fog, from, targets)
		if wind != "":
			out["label"] = chip + "  ·  look " + wind
			out["chip"] = out["label"]
	out["also"] = VaultEntry.others(level, fog, st, best).map(func(o): return [Heist3D.p3(VaultEntry.face(level, o[0], from), 1.95), o[1]])
	return out


func _draw_overlay() -> void:
	var font := Gfx.font()
	var t := Gfx.now()
	if show_paths and state != State.TITLE:
		var labels: Array = []
		for rec in recordings:
			var name := ghost_tag(rec)
			var base: Color = Cosmetics.trail_of(rec["player"], Gfx.PLAYER[rec["player"]])   # progression hook: echo trail colour
			# dashes cached per echo: two draw calls per path instead of one per dash
			var key := "%s|%d" % [name, (rec["path"] as PackedVector2Array).size()]
			if not _dash_cache.has(key):
				var pts: PackedVector2Array = rec["path"]
				var dash := PackedVector2Array()
				for i in range(0, pts.size() - 4, 8):
					dash.append(pts[i])
					dash.append(pts[i + 4])
				_dash_cache[key] = dash
			var dashes: PackedVector2Array = _dash_cache[key]
			var split := 0 if state != State.PLAYING else clampi(ceili(tick / 8.0), 0, dashes.size() / 2) * 2
			if split > 0:
				overlay.draw_multiline(dashes.slice(0, split), Color(base, 0.08), 2.0)
			if split < dashes.size():
				overlay.draw_multiline(dashes.slice(split), Color(base, 0.3), 2.0)
			for m in rec["marks"]:
				var done: bool = m["tick"] < tick and state == State.PLAYING
				var c := Color(base, 0.3 if done else 0.95)
				var soon: bool = state == State.PLAYING and m["tick"] >= tick and m["tick"] - tick < 120
				var r := 4.0 + (2.0 * absf(sin(t * 8.0)) if soon else 0.0)
				overlay.draw_circle(m["pos"], r, c)
				var label := "%s %s %s" % [name, Ui.cap(m["text"]), fmt_time(m["tick"])]
				var w := Gfx.text_w(font, label, 11) + 10
				var lr := Rect2(m["pos"] + Vector2(8, -18), Vector2(w, 16))
				if labels.any(func(q): return (q as Rect2).intersects(lr)):
					continue      # (a key turned ten times in a row smeared into one black bar)
				labels.append(lr)
				Gfx.rrect(overlay, lr, Color(0, 0, 0, 0.55 if not done else 0.2), 5)
				overlay.draw_string(font, lr.position + Vector2(5, 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)
	for p in pings:
		var c: Color = p["color"]
		var left: float = (p["until"] - tick) / float(PING_TICKS)
		var pos: Vector2 = p["pos"] + Vector2(0, -46)
		var ring := 1.0 - left
		overlay.draw_arc(p["pos"], 10 + ring * 26, 0, TAU, 28, Color(c, left * 0.8), 2.0)
		var kind: int = p.get("kind", Actor.PING_GO)
		var kc: Color = [c, Gfx.DANGER, Gfx.GOLD][kind]
		overlay.draw_circle(pos, 12, Color(kc, 0.95))
		overlay.draw_colored_polygon(PackedVector2Array([pos + Vector2(-5, 9), pos + Vector2(5, 9), pos + Vector2(0, 17)]), Color(kc, 0.95))
		Gfx.text_c(overlay, Gfx.bold(), pos + Vector2(0, 1), ["v", "!", "II"][kind], 15, Color.WHITE)
		Gfx.text_c(overlay, Gfx.font(), pos + Vector2(0, -16), ["GO", "DANGER", "WAIT"][kind] + " " + String(p["tag"]), 10, kc.lerp(Color.WHITE, 0.3))
