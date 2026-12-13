extends Node2D
## Echo Loop: co-op time-loop heist.
##
## Online co-op: each player on their own PC, both playing at the same time. When
## the loop ends, the level rewinds and every player's run becomes a ghost that
## replays it exactly. Each loop the crew grows: you + your partner + all your
## ghosts, so heists that need more hands than you have become possible.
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
const L_SELF := {"A": 2, "B": 4}     # your own body: hidden from your first-person camera
const L_ARMS := {"A": 8, "B": 16}    # your arms + held item: only in your camera
const ALL_LAYERS := 0xFFFFF

enum State { TITLE, LOBBY, BRIEFING, PLAYING, REWIND, FAILED, WON, OUT_OF_TURNS }

var test_mode := false
var bot_driven := false       # screenshots: visuals on, input off
var levels: Array = []
var level_index := 0
var level: Level
var overlay: Node2D
var actor_layer: Node2D
var hud: Hud
var heist: Heist3D
var minimap_vp: SubViewport
var views: Array = []          # PlayerView for A and B
var sfx: Sfx
var third_person := false
var mouse_sens := 0.0025
var state: State = State.BRIEFING
var players: Array = ["A"]
var net: Net
var input_override: Callable   # tests: replaces the keyboard for the local player
var menu_sel := 0              # title: 0 solo, 1 host, 2 join
var join_ip := "127.0.0.1"
var typing_ip := false
var lobby_msg := ""
var title_msg := ""
var lockpick: Lockpick
var _pending_bits := 0         # CRACK / END to send with the next input
var deferred_cmds: Array = []
var caught_log: Array = []     # tags cuffed this loop (tests + end-of-loop recap)  # online commands waiting for this PC to finish the loop
var recordings: Array = []     # {player, loop, frames, path, marks}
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

# visual timestamps
var fx_spotted_at := -10.0
var fx_turn_start := -10.0
var fx_card_at := -10.0


func _ready() -> void:
	RenderingServer.set_default_clear_color(Gfx.BG)
	_setup_input()
	levels = Levels.all()
	if not test_mode:
		_save.load(SAVE_PATH)
		join_ip = String(_save.get_value("settings", "join_ip", "127.0.0.1"))
	net = Net.new()
	net.name = "Net"
	net.game = self
	add_child(net)
	net.joined.connect(_on_net_joined)
	net.left.connect(_on_net_left)
	net.failed.connect(_on_net_failed)
	get_viewport().disable_3d = true     # 3D is drawn through the per-player viewports
	minimap_vp = SubViewport.new()
	minimap_vp.size = Vector2i(1024, 544)
	minimap_vp.transparent_bg = true
	minimap_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	minimap_vp.disable_3d = true
	add_child(minimap_vp)
	heist = Heist3D.new()
	heist.game = self
	add_child(heist)
	for i in 2:
		views.append(_make_view(i))
	if not test_mode:
		sfx = Sfx.new()
		add_child(sfx)
		sfx.music(true)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.game = self
	layer.add_child(hud)
	load_level(0)
	if not test_mode:
		state = State.TITLE


func _make_view(i: int) -> PlayerView:
	var v := PlayerView.new()
	v.index = i
	v.player = ["A", "B"][i]
	v.vp = SubViewport.new()
	v.vp.size = Vector2i(1152, 648)
	v.vp.msaa_3d = Viewport.MSAA_2X
	v.vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	v.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(v.vp)
	v.cam = Camera3D.new()
	v.cam.fov = 74.0
	v.cam.near = 0.05
	v.vp.add_child(v.cam)
	v.cam.make_current()
	v.held = Node3D.new()
	v.cam.add_child(v.held)
	v.arms = Node3D.new()
	v.cam.add_child(v.arms)
	return v


func _setup_input() -> void:
	var keys := {
		"p1_up": [KEY_W, KEY_UP], "p1_down": [KEY_S, KEY_DOWN], "p1_left": [KEY_A, KEY_LEFT], "p1_right": [KEY_D, KEY_RIGHT],
		"p1_use": [KEY_E], "p1_throw": [KEY_F], "p1_ping": [KEY_Q],
	}
	var pad := {"p1_use": JOY_BUTTON_A, "p1_throw": JOY_BUTTON_X, "p1_ping": JOY_BUTTON_Y}
	for act in keys:
		if InputMap.has_action(act):
			continue
		InputMap.add_action(act)
		for k in keys[act]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(act, ev)
		if pad.has(act):
			var jb := InputEventJoypadButton.new()
			jb.button_index = pad[act]
			jb.device = -1
			InputMap.action_add_event(act, jb)


# ---------------------------------------------------------------- level / loops

func set_players(n: int) -> void:
	players = ["A", "B"] if n >= 2 else ["A"]


func local_view() -> PlayerView:
	return views[net.local_idx]


## Game-flow changes. Online, these arrive from the host and run on both PCs.
func run_cmd(cmd: String, arg: int) -> void:
	match cmd:
		"level":
			set_players(2 if net.active else players.size())
			load_level(arg)
		"start":
			start_turn()
		"undo":
			undo_turn()
		"briefing":
			_show_briefing()


func _on_net_joined() -> void:
	lobby_msg = "Connected!" if net.is_host else "Connected! Waiting for the host to pick a heist..."
	if net.is_host:
		net.request("level", hud.title_sel)


func _on_net_left(reason: String) -> void:
	net.leave()
	lockpick = null
	set_players(1)
	title_msg = reason
	state = State.TITLE


func _on_net_failed(reason: String) -> void:
	lobby_msg = reason


func _host() -> void:
	var err := net.host()
	if err != "":
		title_msg = err
		return
	var ips := Net.local_ips()
	lobby_msg = "Waiting for your friend to join...\nTell them your IP: %s   (port %d)" % [
		", ".join(ips) if not ips.is_empty() else "127.0.0.1", Net.PORT]
	state = State.LOBBY


func _join() -> void:
	var err := net.join(join_ip.strip_edges())
	if err != "":
		lobby_msg = err
		return
	_save.set_value("settings", "join_ip", join_ip)
	_save.save(SAVE_PATH)
	lobby_msg = "Connecting to %s..." % join_ip
	typing_ip = false


func is_solo() -> bool:
	return players.size() == 1


func max_loops() -> int:
	return int(level.def["max_loops"])


func par() -> int:
	return int(level.def["par_solo"] if is_solo() else level.def["par"])


func load_level(i: int) -> void:
	level_index = clampi(i, 0, levels.size() - 1)
	ghosts.clear()
	lives.clear()
	if level:
		level.get_parent().remove_child(level)
		level.free()
	level = Level.new()
	minimap_vp.add_child(level)
	level.load_level(levels[level_index])
	heist.build(level)
	overlay = Node2D.new()
	level.add_child(overlay)
	overlay.draw.connect(_draw_overlay)
	actor_layer = Node2D.new()
	level.add_child(actor_layer)
	loop_ticks = int(float(level.def["loop_seconds"]) * 60)
	recordings.clear()
	loop_no = 1
	feed.clear()
	if hud:
		hud.confetti.clear()
	_show_briefing()


func _prepare_loop() -> void:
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
	for rec in recordings:
		var g := _spawn(rec["player"], ghost_tag(rec), true)
		g.frames = rec["frames"]
		ghosts.append(g)
	for v in views:
		v.actor = null
	for i in players.size():
		var p: String = players[i]
		var a := _spawn(p, p, false)
		a.facing = Vector2.RIGHT
		lives.append(a)
		cur.append({"frames": PackedInt32Array(), "path": PackedVector2Array(), "marks": []})
		views[i].actor = a
		views[i].yaw = 0.0
		views[i].pitch = -0.08
	heist.rebuild_paths(recordings)


static func ghost_tag(rec: Dictionary) -> String:
	return "%s%d" % [rec["player"], rec["loop"]]


func _spawn(p: String, tag: String, ghost: bool) -> Actor:
	var a := Actor.new()
	a.level = level
	a.player = p
	a.tag = tag
	a.is_ghost = ghost
	a.color = Gfx.PLAYER[p]
	a.position = level.spawns.get(p, Vector2(48, 48))
	a.prev_position = a.position
	actor_layer.add_child(a)
	return a


func _show_briefing() -> void:
	_prepare_loop()
	state = State.BRIEFING
	fx_card_at = Gfx.now()
	message = "%s - loop %d - %d live - %d ghosts" % [level.def["name"], loop_no, lives.size(), ghosts.size()]


func start_turn() -> void:
	caught_log.clear()
	_prepare_loop()
	if net.active:
		net.begin_loop()
	lockpick = null
	_pending_bits = 0
	state = State.PLAYING
	last_event = ""
	freeze_ticks = 0 if test_mode else FREEZE_TICKS
	fx_turn_start = Gfx.now()
	for v in views:
		v.cam_xform = views[0].cam_xform


func undo_turn() -> void:
	if loop_no > 1:
		loop_no -= 1
		recordings = recordings.filter(func(r): return r["loop"] != loop_no)
	_show_briefing()


func is_playing() -> bool:
	return state == State.PLAYING


func state_name() -> String:
	return State.keys()[state]


func rewind_progress() -> float:
	return clampf(float(_rewind_tick) / REWIND_TICKS, 0.0, 1.0)


func best_stars(i: int) -> int:
	return int(_save.get_value("stars", str(i), 0))


func fmt_time(ticks: int) -> String:
	var s := ticks / 60
	return "%d:%02d" % [s / 60, s % 60]


func split_active() -> bool:
	return false   # online: every PC shows only its own player, full screen


# ---------------------------------------------------------------- simulation

func _physics_process(_delta: float) -> void:
	if bot_driven or (test_mode and not net.active):
		return
	if not deferred_cmds.is_empty() and state != State.PLAYING:
		var cmds := deferred_cmds.duplicate()
		deferred_cmds.clear()
		for c in cmds:
			run_cmd(c[0], c[1])
	if state == State.REWIND:
		_rewind_step()
		return
	if state != State.PLAYING:
		return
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
	# online lockstep: schedule our input ahead, then simulate every tick we have both inputs for
	net.push_local(tick, _local_frame())
	for k in 4:
		var ins := net.inputs_at(tick)
		if ins.is_empty() or state != State.PLAYING:
			break
		sim_tick(ins)


func _local_frame() -> int:
	var v := local_view()
	var f: int = input_override.call(v) if input_override.is_valid() else _read_input(v)
	f |= _pending_bits
	_pending_bits = 0
	return f


func _pad_stick(axis_x: JoyAxis, axis_y: JoyAxis) -> Vector2:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return Vector2.ZERO
	var v := Vector2(Input.get_joy_axis(pads[0], axis_x), Input.get_joy_axis(pads[0], axis_y))
	return v if v.length() > 0.25 else Vector2.ZERO


func _read_input(v: PlayerView) -> int:
	var yaw_q := Actor.yaw_to_q(v.yaw)
	if v.actor != null and v.actor.cuffed:
		lockpick = null
	if lockpick != null:
		return Actor.encode(0, 0, yaw_q, false, false, false)   # hands busy: stand still
	var fwd := int(Input.is_action_pressed("p1_up")) - int(Input.is_action_pressed("p1_down"))
	var strafe := int(Input.is_action_pressed("p1_right")) - int(Input.is_action_pressed("p1_left"))
	var stick := _pad_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	if absf(stick.y) > 0.4:
		fwd -= int(signf(stick.y))
	if absf(stick.x) > 0.4:
		strafe += int(signf(stick.x))
	var use := Input.is_action_just_pressed("p1_use")
	if use and interact_prompt(v) == "crack the safe":
		lockpick = Lockpick.new()      # the safe needs the lock-picking puzzle, not a plain E
		use = false
	return Actor.encode(clampi(fwd, -1, 1), clampi(strafe, -1, 1), yaw_q, use,
		Input.is_action_just_pressed("p1_throw"), Input.is_action_just_pressed("p1_ping"))


## Gamepad look for the local player. Runs every frame for smoothness.
func _turn_input(delta: float) -> void:
	if state != State.PLAYING or freeze_ticks > 0:
		return
	var v := local_view()
	var look := _pad_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	v.yaw = wrapf(v.yaw + look.x * PAD_LOOK * delta, -PI, PI)
	v.pitch = clampf(v.pitch - look.y * PAD_LOOK * 0.6 * delta, -1.2, 1.2)


func _lockpick_press() -> void:
	if lockpick == null or lockpick.done:
		return
	var r := lockpick.press()
	match r:
		"hit": _play("button", -2.0, 1.0 + lockpick.pin * 0.15)
		"miss": _play("drop", 0.0, 0.8)
		"done":
			_play("unlock")
			_pending_bits |= Actor.CRACK


## One fixed 1/60 s step. inputs[i] drives lives[i]. Tests call this directly.
func sim_tick(inputs: Array) -> void:
	if state != State.PLAYING:
		return
	level._actors = ghosts + lives
	for g in ghosts:
		if g.cuffed:
			_apply(g, Actor.NEUTRAL)      # frozen; its recording waits for a rescue
		elif g.frame_i < g.frames.size():
			_apply(g, g.frames[g.frame_i])
			g.frame_i += 1
		else:
			g.prev_position = g.position   # recording finished: stand still
			g.walking = false
	var end_vote := false
	for i in lives.size():
		var f: int = inputs[i] if i < inputs.size() else Actor.NEUTRAL
		if f & Actor.END:
			end_vote = true
			f &= ~Actor.END
		if lives[i].cuffed:   # record what really happened: you stood there in cuffs
			f = (f & (1023 | Actor.PING)) | Actor.NEUTRAL
		cur[i]["frames"].append(f)
		_apply(lives[i], f)
		cur[i]["path"].append(lives[i].position)
	var seen := level.step(ghosts + lives)
	for e in level.take_events():
		if " got cuffed by " in e:
			caught_log.append(e.get_slice(" ", 0))
			if e.get_slice(" ", 0).length() > 1:
				_play("paradox", -4.0)   # a ghost got caught: your past self needs rescuing
		last_event = "[%s] %s" % [fmt_time(tick), e]
		_push_feed(e)
	for snd in level.sounds:
		_play(snd[0], -clampf(_dist_to_lives(snd[1]) * 1.2, 0.0, 22.0))
	level.sounds.clear()
	tick += 1
	pings = pings.filter(func(p): return p["until"] > tick)
	if net.active:
		net.check(tick, world_hash())
	if not seen.is_empty():
		_fail(seen)
	elif level.loot_escaped():
		_win()
	elif tick >= loop_ticks or end_vote:
		_end_loop()


## Checksum of everything that matters, to detect online desyncs.
func world_hash() -> int:
	var h := tick
	for a in ghosts + lives:
		h = (h * 31 + int(a.position.x * 8.0)) % 1000000007
		h = (h * 31 + int(a.position.y * 8.0)) % 1000000007
	for it in level.items:
		h = (h * 31 + int(it["pos"].x) + int(it["gone"]) * 7) % 1000000007
	return h


func _dist_to_lives(p: Vector2) -> float:
	var d := 1e9
	for a in lives:
		d = minf(d, a.position.distance_to(p) / 32.0)
	return d


func _play(name: String, db := 0.0, pitch := 1.0) -> void:
	if sfx:
		sfx.play(name, db, pitch)


func _push_feed(text: String) -> void:
	var col := Gfx.TEXT
	if text.begins_with("A"):
		col = Gfx.PLAYER["A"]
	elif text.begins_with("B"):
		col = Gfx.PLAYER["B"]
	feed.push_front({"text": text, "time": Gfx.now(), "color": col})
	if feed.size() > 4:
		feed.pop_back()


func _apply(a: Actor, f: int) -> void:
	a.apply_move(f)
	var did := ""
	if f & Actor.INTERACT:
		did = level.interact(a)
	if f & Actor.CRACK:
		did = level.crack(a)
	if f & Actor.THROW:
		var t := level.throw(a)
		if t != "":
			did = t
	if f & Actor.PING:
		_play("ping", 0.0 if not a.is_ghost else -6.0)
		pings.append({"pos": a.position, "tag": a.tag, "until": tick + PING_TICKS, "color": a.color})
		did = "ping!" if did == "" else did
	var i := lives.find(a)
	if did != "" and i >= 0:
		cur[i]["marks"].append({"tick": tick, "pos": a.position, "text": did})


func _fail(seen: Dictionary) -> void:
	state = State.FAILED
	lockpick = null
	spotted_actor = seen["actor"]
	spotted_by = seen["by"]
	level.alarm = true
	fx_spotted_at = Gfx.now()
	fx_card_at = fx_spotted_at + 0.55
	if spotted_actor == null:
		_play("siren")
		message = "BUSTED! The police arrived at %s." % fmt_time(tick)
		return
	spotted_actor.alert = true
	_play("paradox" if spotted_actor.is_ghost else "alarm")
	if spotted_actor.is_ghost:
		message = "PARADOX! Ghost %s was spotted by %s at %s." % [spotted_actor.tag, spotted_by, fmt_time(tick)]
	else:
		message = "SPOTTED! Player %s was caught by %s at %s." % [spotted_actor.player, spotted_by, fmt_time(tick)]


func _end_loop() -> void:
	lockpick = null
	for i in lives.size():
		recordings.append({"player": players[i], "loop": loop_no, "frames": cur[i]["frames"],
			"path": cur[i]["path"], "marks": cur[i]["marks"]})
	if loop_no >= max_loops():
		state = State.OUT_OF_TURNS
		fx_card_at = Gfx.now()
		message = "OUT OF LOOPS"
		return
	loop_no += 1
	if test_mode:
		_show_briefing()
	else:
		state = State.REWIND
		_rewind_tick = 0
		_play("rewind")


## Visual only: everyone runs backwards along their path, then the next briefing.
func _rewind_step() -> void:
	_rewind_tick += 1
	var k := rewind_progress()
	var e := k * k * (3.0 - 2.0 * k)
	var all: Array = ghosts + lives
	for i in mini(all.size(), recordings.size()):
		var p: PackedVector2Array = recordings[i]["path"]
		if p.is_empty():
			continue
		var idx := int((1.0 - e) * (p.size() - 1))
		all[i].prev_position = all[i].position
		all[i].position = p[idx]
		all[i].walking = true
		all[i].mark_walking()
	if _rewind_tick >= REWIND_TICKS:
		_show_briefing()


func _win() -> void:
	state = State.WON
	lockpick = null
	fx_card_at = Gfx.now()
	_play("win")
	var p := par()
	last_stars = 3 if loop_no <= p else (2 if loop_no <= p + 1 else 1)
	message = "HEIST COMPLETE in loop %d (%d stars)" % [loop_no, last_stars]
	if not test_mode and last_stars > best_stars(level_index):
		_save.set_value("stars", str(level_index), last_stars)
		_save.save(SAVE_PATH)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if lockpick != null:
			return
		var v := local_view()
		v.yaw = wrapf(v.yaw + event.relative.x * mouse_sens, -PI, PI)
		v.pitch = clampf(v.pitch - event.relative.y * mouse_sens, -1.35, 1.35)
		return
	if event is InputEventMouseButton and event.pressed and state == State.PLAYING:
		if lockpick != null and event.button_index == MOUSE_BUTTON_LEFT:
			_lockpick_press()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	# lock-picking puzzle: E / Space / gamepad A set a pin, Esc / gamepad B gives up
	if lockpick != null and state == State.PLAYING and event.is_pressed() and not event.is_echo():
		if event is InputEventKey and event.physical_keycode in [KEY_E, KEY_SPACE]:
			_lockpick_press()
			return
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
			_lockpick_press()
			return
		if (event is InputEventKey and event.physical_keycode in [KEY_ESCAPE, KEY_BACKSPACE]) \
				or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B):
			lockpick = null
			return
	# typing the host's IP address
	if typing_ip and event is InputEventKey and event.pressed:
		var kc: int = event.physical_keycode
		if kc == KEY_BACKSPACE:
			join_ip = join_ip.left(-1)
		elif kc in [KEY_ENTER, KEY_KP_ENTER]:
			_join()
		elif kc == KEY_ESCAPE:
			typing_ip = false
			net.leave()
			state = State.TITLE
		elif event.unicode > 0 and join_ip.length() < 40:
			var ch := char(event.unicode)
			if ch in "0123456789.abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-:":
				join_ip += ch
		return
	var k := -1
	if event is InputEventKey and event.pressed and not event.echo:
		k = event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:
		# gamepad: START = space (start / retry), BACK = undo
		match event.button_index:
			JOY_BUTTON_START: k = KEY_SPACE
			JOY_BUTTON_BACK: k = KEY_BACKSPACE
			JOY_BUTTON_DPAD_LEFT: k = KEY_LEFT
			JOY_BUTTON_DPAD_RIGHT: k = KEY_RIGHT
	if k < 0:
		return
	match state:
		State.TITLE:
			if k in [KEY_A, KEY_LEFT]:
				hud.title_sel = posmod(hud.title_sel - 1, levels.size())
			elif k in [KEY_D, KEY_RIGHT]:
				hud.title_sel = posmod(hud.title_sel + 1, levels.size())
			elif k in [KEY_W, KEY_UP]:
				menu_sel = posmod(menu_sel - 1, 3)
			elif k in [KEY_S, KEY_DOWN]:
				menu_sel = posmod(menu_sel + 1, 3)
			elif k in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
				title_msg = ""
				match menu_sel:
					0:
						set_players(1)
						load_level(hud.title_sel)
					1:
						_host()
					2:
						typing_ip = true
						lobby_msg = ""
						state = State.LOBBY
			return
		State.LOBBY:
			if k == KEY_ESCAPE:
				net.leave()
				state = State.TITLE
			return
		State.BRIEFING:
			if k == KEY_SPACE:
				net.request("start")
			elif k == KEY_BACKSPACE:
				net.request("undo")
			elif k == KEY_BRACKETRIGHT:
				net.request("level", posmod(level_index + 1, levels.size()))
			elif k == KEY_BRACKETLEFT:
				net.request("level", posmod(level_index - 1, levels.size()))
		State.PLAYING:
			if k == KEY_ENTER or k == KEY_KP_ENTER:
				_pending_bits |= Actor.END     # ends the loop on both PCs at the same tick
			elif k == KEY_ESCAPE:
				net.request("briefing")
				return
		State.FAILED:
			if k == KEY_SPACE:
				net.request("start")
			elif k == KEY_BACKSPACE:
				net.request("undo")
		State.WON:
			if k == KEY_N and level_index < levels.size() - 1:
				net.request("level", level_index + 1)
		State.OUT_OF_TURNS:
			if k == KEY_BACKSPACE:
				net.request("undo")
	if k == KEY_V:
		third_person = not third_person
	elif k == KEY_M and sfx:
		sfx.toggle_mute()
	if k == KEY_ESCAPE and state != State.PLAYING:
		hud.title_sel = level_index
		if net.active:
			net.leave()
			set_players(1)
			title_msg = "You left the online game."
		state = State.TITLE
	elif k == KEY_R and state != State.PLAYING:
		net.request("level", level_index)


# ---------------------------------------------------------------- views & cameras

func _process(delta: float) -> void:
	if level == null or test_mode:
		return
	var playing := state == State.PLAYING
	var want_mouse := Input.MOUSE_MODE_CAPTURED if playing else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want_mouse and DisplayServer.window_is_focused() and not bot_driven:
		Input.mouse_mode = want_mouse
	_turn_input(delta)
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
	heist.ceiling_visible = playing
	heist.hide_all_actors = state == State.TITLE
	heist.set_overhead(not playing and state != State.FAILED and state != State.WON)
	heist.update(delta, ghosts + lives, pings, playing or state == State.REWIND)
	_layout_views()
	_update_cameras(delta)
	heist.view_pos = local_view().cam.global_position
	for v in views:
		_update_held_view(v)
		_update_fp_arms(v)
		if playing and v.actor and v.actor.walking and freeze_ticks == 0:
			v.step_t -= delta
			if v.step_t <= 0.0:
				v.step_t = 0.26
				_play("step", -8.0, randf_range(0.85, 1.2))
	if overlay:
		overlay.queue_redraw()


func _layout_views() -> void:
	var win := Vector2(get_window().size)
	var scale := minf(win.x / Hud.W, win.y / Hud.H)
	for v in views:
		v.active = v.index == net.local_idx
		v.rect = Rect2(0, 0, Hud.W, Hud.H)
		var want := Vector2i((v.rect.size * scale).round())
		if v.vp.size != want:
			v.vp.size = want
		var mode := SubViewport.UPDATE_ALWAYS if v.active else SubViewport.UPDATE_DISABLED
		if v.vp.render_target_update_mode != mode:
			v.vp.render_target_update_mode = mode


func _overhead_xform() -> Transform3D:
	var c := heist.center3()
	# with the briefing sidebar on the left, frame the map in the right part of the screen
	var shift := Vector3(-17, 0, 0) if state == State.BRIEFING else Vector3.ZERO
	var t := Transform3D(Basis(), c + shift + Vector3(0, 38, 24))
	return t.looking_at(c + shift + Vector3(0, 0, 2.0), Vector3.UP)


func _fps_xform(v: PlayerView) -> Transform3D:
	var p := heist.render_pos(v.actor)
	var moving := v.actor.walking and freeze_ticks == 0
	v.bob += get_process_delta_time() * (11.0 if moving else 0.0)
	var bob := sin(v.bob) * 0.035 if moving else 0.0
	var t := Transform3D()
	t.basis = Basis.from_euler(Vector3(v.pitch, Heist3D.yaw_of(Vector2.from_angle(v.yaw)), 0))
	t.origin = Heist3D.p3(p, Heist3D.EYE + bob)
	return t


func _tp_xform(v: PlayerView) -> Transform3D:
	var p := heist.render_pos(v.actor)
	var t := Transform3D()
	t.basis = Basis.from_euler(Vector3(clampf(v.pitch - 0.22, -0.9, 0.2), Heist3D.yaw_of(Vector2.from_angle(v.yaw)), 0))
	var back := Vector2.from_angle(v.yaw + PI)
	var room: float = level._ray_len(p, back.angle(), 56.0) * Heist3D.S - 0.35
	var dist := clampf(room, 0.6, 3.0)
	t.origin = Heist3D.p3(p, 1.1) + t.basis.z * dist
	t.origin.y = minf(t.origin.y, 1.75)    # stay under the hanging lamps
	return t


func _update_cameras(delta: float) -> void:
	var now := Gfx.now()
	var target := _overhead_xform()
	var smooth := 3.0
	match state:
		State.TITLE:
			var c := heist.center3()
			var a := now * 0.06
			target = Transform3D(Basis(), c + Vector3(cos(a) * 34.0, 22.0, sin(a) * 24.0)).looking_at(c, Vector3.UP)
			smooth = 2.0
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
	for v in views:
		if not v.active:
			continue
		if playing and v.actor:
			var fpx := _tp_xform(v) if third_person else _fps_xform(v)
			if freeze_ticks > 0:
				var k := 1.0 - float(freeze_ticks) / FREEZE_TICKS
				k = k * k * (3.0 - 2.0 * k)
				v.cam.global_transform = v.cam_xform.interpolate_with(fpx, k)
			else:
				v.cam.global_transform = fpx
				v.cam_xform = fpx
		else:
			v.cam_xform = v.cam_xform.interpolate_with(target, 1.0 - exp(-delta * smooth))
			v.cam.global_transform = v.cam_xform
		var since := now - fx_spotted_at
		if since < 0.4:
			var amp := 0.12 * (1.0 - since / 0.4)
			v.cam.global_position += Vector3(randf_range(-amp, amp), randf_range(-amp, amp), randf_range(-amp, amp))
		var mask := ALL_LAYERS & ~L_ARMS["A"] & ~L_ARMS["B"]
		if playing and v.actor:
			mask |= L_ARMS[v.player]
			if not third_person:
				mask &= ~L_SELF[v.player]
		v.cam.cull_mask = mask


func _update_fp_arms(v: PlayerView) -> void:
	var show := state == State.PLAYING and v.actor != null and v.active and not third_person
	v.arms.visible = show
	if not show:
		return
	if not v.arms_built:
		var col: Color = Gfx.PLAYER[v.player]
		var sleeve := Cute.toon(col, Color(0.97, 0.96, 0.93), 14.0, 0.3, false)
		var glove := Cute.toon(Color(0.98, 0.98, 1.0), Color.WHITE, 0.0, 0.6, false)
		for side in [-1.0, 1.0]:
			var arm := Node3D.new()
			arm.name = "L" if side < 0 else "R"
			arm.rotation = Vector3(-1.25, 0.18 * -side, 0)
			v.arms.add_child(arm)
			var cap := CapsuleMesh.new()
			cap.radius = 0.034
			cap.height = 0.34
			var parts := [[cap, sleeve, Vector3(0, 0.12, 0)], [Cute.sphere(0.052), glove, Vector3(0, 0.3, 0)],
				[Cute.sphere(0.022), glove, Vector3(-0.045 * side, 0.29, -0.015)]]
			for part in parts:
				var m := MeshInstance3D.new()
				m.mesh = part[0]
				m.material_override = part[1]
				m.position = part[2]
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				m.layers = L_ARMS[v.player]
				arm.add_child(m)
		v.arms_built = true
	var moving := v.actor.walking and freeze_ticks == 0
	var sway := sin(v.bob) * (0.025 if moving else 0.0)
	var holding := v.actor.held != null
	for arm in v.arms.get_children():
		var side := -1.0 if arm.name == "L" else 1.0
		var reach := 0.12 if holding else 0.0
		arm.position = Vector3(0.3 * side - side * reach * 0.8, -0.46 + sway * side + reach * 0.6, -0.5 - reach)
		arm.visible = holding or side > 0.0 or moving


func _update_held_view(v: PlayerView) -> void:
	var kind := ""
	if state == State.PLAYING and v.actor and v.actor.held != null and not third_person:
		kind = v.actor.held["kind"]
	if kind != v.held_kind:
		for c in v.held.get_children():
			c.free()
		if kind != "":
			var n := heist._make_item(kind)
			n.scale = Vector3.ONE * {"gold": 0.32, "loot": 0.4}.get(kind, 0.6)
			v.held.add_child(n)
			Heist3D.set_layers(n, L_ARMS[v.player])
		v.held_kind = kind
	if kind != "":
		v.held.position = Vector3(0.0, -0.2 + sin(v.bob) * 0.01, -0.62)
		v.held.rotation = Vector3(0.2, 0.6 + sin(Gfx.now()) * 0.05, 0)


func interact_prompt(v: PlayerView) -> String:
	if state != State.PLAYING or v.actor == null:
		return ""
	return level.interact_preview(v.actor)


## Where this player should head next: the loot, or the exit once someone has it.
func objective(v: PlayerView) -> Dictionary:
	for it in level.items:
		if it["kind"] != "loot" or it["gone"]:
			continue
		if it["carrier"] == null:
			return {"pos": Heist3D.p3(it["pos"], 1.0), "label": "LOOT", "col": Gfx.GOLD}
		var c: Vector2 = Level.center(level.exit_cells[0])
		var mine: bool = it["carrier"] == v.actor
		return {"pos": Heist3D.p3(c, 1.4), "label": "EXIT" if mine else "EXIT (with loot)", "col": Gfx.GOOD}
	return {}


func _draw_overlay() -> void:
	var font := Gfx.font()
	var t := Gfx.now()
	if show_paths and state != State.TITLE:
		for rec in recordings:
			var name := ghost_tag(rec)
			var base: Color = Gfx.PLAYER[rec["player"]]
			var pts: PackedVector2Array = rec["path"]
			for i in range(0, pts.size() - 4, 8):
				var ahead: bool = state != State.PLAYING or i >= tick
				overlay.draw_line(pts[i], pts[i + 4], Color(base, 0.3 if ahead else 0.08), 2.0)
			for m in rec["marks"]:
				var done: bool = m["tick"] < tick and state == State.PLAYING
				var c := Color(base, 0.3 if done else 0.95)
				var soon: bool = state == State.PLAYING and m["tick"] >= tick and m["tick"] - tick < 120
				var r := 4.0 + (2.0 * absf(sin(t * 8.0)) if soon else 0.0)
				overlay.draw_circle(m["pos"], r, c)
				var label := "%s %s %s" % [name, m["text"], fmt_time(m["tick"])]
				var w := Gfx.text_w(font, label, 11) + 10
				var lr := Rect2(m["pos"] + Vector2(8, -18), Vector2(w, 16))
				Gfx.rrect(overlay, lr, Color(0, 0, 0, 0.55 if not done else 0.2), 5)
				overlay.draw_string(font, lr.position + Vector2(5, 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)
	for p in pings:
		var c: Color = p["color"]
		var left: float = (p["until"] - tick) / float(PING_TICKS)
		var pos: Vector2 = p["pos"] + Vector2(0, -46)
		var ring := 1.0 - left
		overlay.draw_arc(p["pos"], 10 + ring * 26, 0, TAU, 28, Color(c, left * 0.8), 2.0)
		overlay.draw_circle(pos, 12, Color(c, 0.95))
		overlay.draw_colored_polygon(PackedVector2Array([pos + Vector2(-5, 9), pos + Vector2(5, 9), pos + Vector2(0, 17)]), Color(c, 0.95))
		Gfx.text_c(overlay, Gfx.bold(), pos + Vector2(0, 1), "!", 17, Color.WHITE)
