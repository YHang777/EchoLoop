class_name LoopChoice
extends Node
## Between loops: "Rewind replay" or "Start".
##
## When a loop ends (time up or the crew's "I'm done" vote) and the next briefing comes up,
## two choices show over it: "Rewind replay" plays the loop that just ended back on the map
## overview at speed (every body's real route, the crew and the echoes, plus the key moments:
## doors, alarms, cuffs, the safe), and "Start" begins the next loop. If nobody chooses, a
## visible 3 s countdown starts the loop by itself.
##
## Online: everyone sees the choice. Any player picking Rewind replay sends the "replay"
## command (host-relayed like "start", net.gd CLIENT_CMDS), so the whole crew watches it
## together; after it the choice comes back with a fresh countdown. Any player can skip the
## replay with Start. The countdown is host-authoritative: only the host's clock sends
## "start", so the crew begins the loop together (the clients' countdowns are display only).
##
## Never the simulation: the replay only moves the briefing's bodies for display (the next
## loop's _prepare_loop rebuilds them), the tracking reads positions after each sim tick and
## writes nothing back, and the sim simply waits in the briefing before the next loop's first
## tick, as it always did. sim_hash stays golden. Off in tests unless `forced`.

const COUNT := 3.0              # s: the auto-start countdown
const REPLAY_MIN := 4.0         # s: the replay's length on screen (a short loop)...
const REPLAY_MAX := 10.0        # ... and at most (a long one)
const TRACK_EVERY := 2          # ticks between tracked positions
const EVENT_SHOW := 1.6         # s: an event's pop-up over the map

enum { CLOSED, CHOICE, REPLAY }

var game
var forced := false             # tests: on in test_mode too
var auto := true                # _process runs the clock (tests step it with update())
## The shared state (pure logic: core_step / core_cmd, also driven by the online test).
var st := {"mode": CLOSED, "left": COUNT, "fired": false, "rt": 0.0, "ticks": 1, "speed": 1.0, "by": -1, "queued": false}
var stats := {"opened": 0, "auto": 0, "replays": 0, "starts": 0, "ended": 0}
var last := {}                  # the loop that just ended: {"loop", "ticks", "bodies": [{tag, player, ghost, path}], "events"}

var _track: Array = []          # per body this loop: PackedVector2Array, one point every TRACK_EVERY ticks
var _gtrack: Array = []         # per guard this loop: {"p": positions, "a": facing angles, "s": states}, same step
var _posed := false             # replay: the guards were posed for display (the briefing rebuilds them after)
var _events: Array = []         # this loop: [{"tick", "pos", "text", "col"}]
var _pending := false           # a loop just ended: the next briefing opens the choice
var _actors: Array = []         # replay: [Actor, body index]
var _shown := {}                # replay: event index -> when it popped (real s)
var _opened_at := -10.0
var _layer: CanvasLayer
var _ui: Control
var _hits: Array = []           # [[Rect2, "replay" / "start" / "back"]]
var _hover := ""
var _tick_n := -1               # the countdown's last whole second sounded (a soft tick each; sound only)
var _replay_end_at := -10.0     # real s: when the replay last ended (Esc / Backspace / B are swallowed a moment after)
const BACK_GUARD := 1.0         # s: a "Back" pressed a beat late must not undo the loop just recorded


func _ready() -> void:
	name = "LoopChoice"
	_layer = CanvasLayer.new()
	_layer.layer = 6            # over the HUD (1) and the touch controls (4); under the hideout menus
	add_child(_layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	_layer.add_child(_ui)


func enabled() -> bool:
	return game != null and (forced or not (game.test_mode or game.bot_driven))


func mode() -> int:
	return int(st["mode"])


func replaying() -> bool:
	return mode() == REPLAY


func is_open() -> bool:
	return mode() != CLOSED


## (design_hud.gd) while the choice panel is up, the tip cards sit in the map area beside the
## briefing card (x centre, max width), under the panel: clear of the card and of each other.
func tip_area(sz: Vector2) -> Vector2:
	if mode() != CHOICE:
		return Vector2(-1, -1)
	var x0 := _card_right(sz) + 20.0
	return Vector2((x0 + sz.x - 20.0) / 2.0, minf(680.0, sz.x - 20.0 - x0 - 40.0))


## (design_hud.gd) how far the tip cards move down to sit under the choice panel.
func tip_push() -> float:
	if mode() != CHOICE:
		return 0.0
	return 112.0 if not Ui.compact else 78.0


# ---------------------------------------------------------------- pure rules (tests)

## Advances the choice by delta seconds. `authority`: this PC's clock may start the loop (the
## host, or offline). `hold`: the clock waits (offline menus, the guide). Returns "start" when
## the countdown runs out on the authority (send the start command), "ended" when a replay
## finishes, else "".
static func core_step(s: Dictionary, delta: float, authority: bool, hold := false) -> String:
	match int(s["mode"]):
		CHOICE:
			if hold or bool(s["fired"]):
				return ""
			s["left"] = maxf(float(s["left"]) - delta, 0.0)
			if float(s["left"]) <= 0.0:
				s["fired"] = true
				return "start" if authority else ""
		REPLAY:
			s["rt"] = float(s["rt"]) + delta * 60.0 * float(s["speed"])
			if float(s["rt"]) >= float(s["ticks"]):
				s["mode"] = CHOICE          # the replay is over: the choice again, a fresh countdown
				s["left"] = COUNT
				s["fired"] = false
				return "ended"
	return ""


## A crew command reaching this PC: "open" (a loop just ended), "replay" (anyone picked it),
## "start" (the loop began), "close".
static func core_cmd(s: Dictionary, cmd: String, ticks := 1, by := -1) -> void:
	match cmd:
		"open":
			s["mode"] = CHOICE
			s["left"] = COUNT
			s["fired"] = false
			s["rt"] = 0.0
			s["ticks"] = maxi(ticks, 1)
			s["speed"] = replay_speed(ticks)
		"replay":
			if int(s["mode"]) == CHOICE:
				s["mode"] = REPLAY
				s["rt"] = 0.0
				s["fired"] = false
				s["by"] = by
		"start", "close":
			s["mode"] = CLOSED


## Replay speed for a loop of `ticks`: it plays in REPLAY_MIN..REPLAY_MAX seconds.
static func replay_speed(ticks: int) -> float:
	var secs := float(ticks) / 60.0
	var dur := clampf(secs / 6.0, REPLAY_MIN, REPLAY_MAX)
	return maxf(secs / dur, 1.0)


# ---------------------------------------------------------------- game hooks

## game.sim_tick, after level.step: where every body is (display data, never read by the sim).
func track(tick: int, ghosts: Array, lives: Array) -> void:
	if not enabled():
		return
	var n := ghosts.size() + lives.size()
	if tick <= 1 or _track.size() != n:
		if tick <= 1:
			_events.clear()
		_track.clear()
		for i in n:
			_track.append(PackedVector2Array())
	if tick % TRACK_EVERY != 0:
		return
	var i := 0
	for a in ghosts:
		_track[i].append(a.position)
		i += 1
	for a in lives:
		_track[i].append(a.position)
		i += 1
	# the guards too (the cat and its chase): read only, like the bodies
	var gs: Array = game.level.guards if game.level != null else []
	if tick <= 1 or _gtrack.size() != gs.size():
		_gtrack.clear()
		for g in gs:
			_gtrack.append({"p": PackedVector2Array(), "a": PackedFloat32Array(), "s": PackedByteArray(), "type": GuardTypes.type_of(g)})
	for k in gs.size():
		var g: Dictionary = gs[k]
		var gt: Dictionary = _gtrack[k]
		gt["p"].append(g["pos"])      # (in place: a typed copy of a packed array would append to the copy)
		gt["a"].append((g["dir"] as Vector2).angle())
		gt["s"].append(clampi(int(g["state"]), 0, 255))


## game.sim_tick: a sim event ("A unlocked the door"), kept for the replay's key moments.
func note(tick: int, e: String) -> void:
	if not enabled() or e.contains("pocketed a coin") or e.begins_with("ping"):
		return
	if _events.size() >= 64:
		return
	var tag := e.get_slice(" ", 0)
	var pos := Vector2.INF
	var col: Color = Gfx.TEXT
	if e.begins_with("ALARM!"):
		pos = game.level.alarm_src.get("pos", Vector2.INF)
		col = Gfx.DANGER
		tag = e.get_slice(" ", 1)
	for a in game.ghosts + game.lives:
		if a.tag == tag:
			if pos == Vector2.INF:
				pos = a.position
			if not e.begins_with("ALARM!"):
				col = Gfx.PLAYER.get(a.player, Gfx.TEXT)
			break
	if e.contains("got cuffed"):
		col = Gfx.DANGER
	var txt: String = game._feed_words(e, game.feed_names() if game.has_method("feed_names") else [])
	txt = txt.replace("[use]", "").strip_edges()
	_events.append({"tick": tick, "pos": pos, "text": Ui.cap(txt), "col": col})


## game._end_loop (before the recordings are added): keeps the loop that just ended.
func loop_ended() -> void:
	if not enabled():
		return
	var bodies: Array = []
	var all: Array = game.ghosts + game.lives
	var have := _track.size() == all.size()
	for i in all.size():
		var a: Actor = all[i]
		var path := PackedVector2Array()
		if have:
			path = _track[i]
		else:      # (not tracked: the recorded paths, thinned to the same step)
			var src: PackedVector2Array = _rec_path(a.tag) if a.is_ghost else game.cur[i - game.ghosts.size()]["path"]
			for k in range(0, src.size(), TRACK_EVERY):
				path.append(src[k])
		bodies.append({"tag": a.tag, "player": a.player, "ghost": a.is_ghost, "path": path})
	last = {"loop": game.loop_no, "ticks": maxi(game.tick, 1), "bodies": bodies, "events": _events.duplicate(),
		"guards": _gtrack.duplicate() if game.level != null and _gtrack.size() == game.level.guards.size() else []}
	_track.clear()
	_gtrack.clear()
	_events.clear()
	_pending = true


func _rec_path(tag: String) -> PackedVector2Array:
	for r in game.recordings:
		if game.ghost_tag(r) == tag:
			return r["path"]
	return PackedVector2Array()


## game._show_briefing (end): the briefing after a loop opens the choice; any other one closes it.
func on_briefing() -> void:
	if game.level != null and game.level.rush:
		_pending = false
		close()      # (the Rush has its own screen between loops)
		return
	_actors.clear()     # (_show_briefing has just rebuilt the bodies)
	if _pending and enabled() and not last.is_empty():
		_pending = false
		var q: bool = st["queued"]
		core_cmd(st, "open", int(last["ticks"]))
		st["queued"] = false
		stats["opened"] += 1
		_opened_at = Gfx.now()
		if q:
			start_replay(int(st["by"]))     # someone picked it while this PC was still rewinding
		return
	_pending = false
	close()


## run_cmd("replay"): show the replay (on every PC).
func start_replay(by := -1) -> void:
	if not enabled():
		return
	if game.state_name() == "REWIND" and _pending:
		st["queued"] = true
		st["by"] = by
		return
	if mode() != CHOICE or last.is_empty() or game.state_name() != "BRIEFING":
		return
	core_cmd(st, "replay", 1, by)
	stats["replays"] += 1
	_shown.clear()
	_actors.clear()
	# the briefing's bodies: the old echoes first (same order as the loop's), then the new ones
	# (the crew's own runs); the live crew walks its own route too
	var nb: int = (last["bodies"] as Array).size()
	for i in mini(game.ghosts.size(), nb):
		_actors.append([game.ghosts[i], i])
	for a in game.lives:
		for k in range(nb - 1, -1, -1):
			var b: Dictionary = last["bodies"][k]
			if not bool(b["ghost"]) and String(b["player"]) == a.player:
				_actors.append([a, k])
				break
	_pose()


## Back from the replay to the choice (Esc on this PC).
func end_replay() -> void:
	_replay_end_at = Gfx.now()
	if mode() == REPLAY:
		st["mode"] = CHOICE
		st["left"] = COUNT
		st["fired"] = false
	stats["ended"] += 1
	_restore()


func close() -> void:
	if mode() == REPLAY:
		_restore()
	core_cmd(st, "close")
	_actors.clear()
	_posed = false


## The briefing's bodies (and guards) back where the briefing put them (display only).
func _restore() -> void:
	if _actors.is_empty() and not _posed:
		return
	_actors.clear()
	_posed = false
	if game.state_name() == "BRIEFING":
		game._prepare_loop()


func choose_replay() -> void:
	if mode() != CHOICE:
		return
	game.net.request("replay", game.net.local_idx if game.net.active else 0)


func choose_start() -> void:
	stats["starts"] += 1
	game.net.request("start")
	if game.state_name() != "BRIEFING":
		close()


## The clock: offline menus (and the guide) hold it; online the host's clock rules.
func hold() -> bool:
	if game.get("guide") != null and game.guide.active:
		return true          # the guide waits for the player's own pick
	if game.net.active:
		return false
	if game.get("focused") == false:
		return true          # offline, the window is in the background: nobody is here to choose
	if game.pause_open or game.settings_open or not game.confirm.is_empty() or game.dealing != "":
		return true
	return game.prog != null and game.prog.ui_blocking()


## The level-load curtain (load_curtain.gd) is still over the screen.
func _curtain_up() -> bool:
	var cu = game.get("curtain")
	return cu != null and cu.is_up()


func update(delta: float) -> void:
	if mode() == CLOSED:
		return
	if game.state_name() != "BRIEFING":
		close()
		return
	if _curtain_up() and mode() == CHOICE:
		_opened_at = Gfx.now()      # (the panel fades in once the load curtain is off)
		if not game.net.active:
			return                  # offline the 3 s start counting then, too
	var authority: bool = not game.net.active or game.net.is_host
	var r := core_step(st, delta, authority, hold())
	var sec := ceili(float(st["left"])) if mode() == CHOICE and not bool(st["fired"]) and not hold() else -1
	if sec != _tick_n:
		if sec > 0 and sec < _tick_n:
			game._play_ui("choice_tick", 0.0, [1.0, 1.06, 1.12][clampi(3 - sec, 0, 2)])     # 2, 1: a little higher
		_tick_n = sec
	if r == "start":
		stats["auto"] += 1
		game.net.request("start")
		if game.state_name() != "BRIEFING":
			close()          # (offline the loop began at once)
	elif r == "ended":
		stats["ended"] += 1
		_replay_end_at = Gfx.now()
		_restore()
	elif replaying():
		_pose()


func _process(delta: float) -> void:
	if auto and game != null:
		update(delta)
	if _ui != null:
		var vis := _visible()
		if _ui.visible != vis:
			_ui.visible = vis
		if vis:
			_ui.queue_redraw()


func _visible() -> bool:
	if game == null or mode() == CLOSED or game.state_name() != "BRIEFING":
		return false
	return not _modal()


# ---------------------------------------------------------------- replay pose

func _at(path: PackedVector2Array, t: float) -> Vector2:
	if path.is_empty():
		return Vector2.INF
	var f := clampf(t / TRACK_EVERY, 0.0, path.size() - 1.0)
	var i := int(f)
	return path[i].lerp(path[mini(i + 1, path.size() - 1)], f - i)


func _pose() -> void:
	var t: float = st["rt"]
	_pose_guards(t)
	for e in _actors:
		var a: Actor = e[0]
		if not is_instance_valid(a):
			continue
		var p := _at(last["bodies"][e[1]]["path"], t)
		if p == Vector2.INF:
			continue
		var d := p - a.position
		a.prev_position = a.position
		a.position = p
		a.walking = d.length() > 0.3
		if a.walking:
			a.facing = d.normalized()
			a.mark_walking()


## The replay's frame (sim px): every tracked route and guard walk of the last loop, with a
## margin of 4 tiles, at least 24 x 13 tiles, inside `whole` (the level).
func replay_bounds(whole: Rect2) -> Rect2:
	if last.is_empty():
		return whole
	var key := [last.get("loop", 0), last.get("ticks", 0), (last["bodies"] as Array).size(), whole]
	if key == _bounds_key:
		return _bounds
	_bounds_key = key
	_bounds = _measure(whole)
	return _bounds


var _bounds_key: Array = []
var _bounds := Rect2()


func _measure(whole: Rect2) -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for b in last["bodies"]:
		for p in (b["path"] as PackedVector2Array):
			lo = lo.min(p)
			hi = hi.max(p)
	for gt in last.get("guards", []):
		for p in (gt["p"] as PackedVector2Array):
			if _scouted(p):
				lo = lo.min(p)
				hi = hi.max(p)
	if lo.x == INF:
		return whole
	var r := Rect2(lo, hi - lo).grow(4.0 * Level.TILE)
	var want := Vector2(24.0, 13.0) * Level.TILE
	var gx := maxf(0.0, (want.x - r.size.x) / 2.0)
	var gy := maxf(0.0, (want.y - r.size.y) / 2.0)
	r = r.grow_individual(gx, gy, gx, gy).intersection(whole)
	return r if r.has_area() else whole


## A spot the crew has scouted (the tablet's fog): the replay shows guards only there.
func _scouted(p: Vector2) -> bool:
	return game.level == null or game.level._known(Level.cell_of(p))


## The replay's guards where they were (the Night Cat chasing its dot included): their
## position, facing and state, for the 3D figures only. Display: level.reset() in the next
## _prepare_loop (end of the replay, or the loop's start) puts every guard back.
func _pose_guards(t: float) -> void:
	var gtr: Array = last.get("guards", [])
	var gs: Array = game.level.guards if game.level != null else []
	if gtr.is_empty() or gtr.size() != gs.size() or game.state_name() != "BRIEFING":
		return
	_posed = true
	for k in gs.size():
		var g: Dictionary = gs[k]
		var path: PackedVector2Array = gtr[k]["p"]
		var p := _at(path, t)
		if p == Vector2.INF:
			continue
		var i := clampi(int(t / TRACK_EVERY), 0, path.size() - 1)
		g["prev"] = g["pos"]
		g["pos"] = p
		g["dir"] = Vector2.from_angle(float((gtr[k]["a"] as PackedFloat32Array)[i]))
		g["state"] = int((gtr[k]["s"] as PackedByteArray)[i])


# ---------------------------------------------------------------- input

func _modal() -> bool:
	return game.pause_open or game.settings_open or not game.confirm.is_empty() or game.intro != null \
		or (game.prog != null and game.prog.ui_blocking()) or game.dealing != ""


func _input(event: InputEvent) -> void:
	if game == null or mode() == CLOSED or game.state_name() != "BRIEFING" or _modal():
		return
	var vpt := get_viewport()
	var tap: bool = event is InputEventScreenTouch and event.pressed
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if tap or click or event is InputEventMouseMotion:
		var p: Vector2 = _ui.get_global_transform_with_canvas().affine_inverse() * event.position
		var over := ""
		for h in _hits:
			if (h[0] as Rect2).grow(6.0).has_point(p):
				over = String(h[1])
				break
		if event is InputEventMouseMotion:
			_hover = over
			return
		if over == "":
			return
		if click and Touch.on:
			vpt.set_input_as_handled()      # (the finger's own touch event did it)
			return
		_pick(over)
		vpt.set_input_as_handled()
		return
	if not event.is_pressed() or event.is_echo():
		return
	var k := -1
	if event is InputEventKey:
		k = event.physical_keycode
	elif event is InputEventJoypadButton:
		k = {JOY_BUTTON_DPAD_LEFT: KEY_P, JOY_BUTTON_B: KEY_BACKSPACE if mode() == REPLAY else -1,
			JOY_BUTTON_BACK: KEY_BACKSPACE}.get(event.button_index, -1)
		if event.button_index == JOY_BUTTON_B and back_guarded():
			k = KEY_ESCAPE
	if k in [KEY_ESCAPE, KEY_BACKSPACE] and back_guarded():
		vpt.set_input_as_handled()      # the replay just ended: a late "Back" goes nowhere (no undo, no menu)
		return
	if k == KEY_P and mode() == CHOICE:
		_pick("replay")
		vpt.set_input_as_handled()
	elif k in [KEY_ESCAPE, KEY_BACKSPACE] and mode() == REPLAY:
		_pick("back")
		vpt.set_input_as_handled()


## The replay ended (or was backed out of) less than BACK_GUARD s ago, and the choice is up.
func back_guarded() -> bool:
	return mode() == CHOICE and Gfx.now() - _replay_end_at < BACK_GUARD


func _pick(what: String) -> void:
	match what:
		"replay":
			game._play_ui("rewind_whoosh")
			choose_replay()
		"start":
			game._play_ui("start_swish")
			choose_start()
		"back":
			game._play_ui("button", -11.0, 0.8)
			end_replay()


# ---------------------------------------------------------------- drawing

func _draw_ui() -> void:
	_hits.clear()
	if not _visible() or _curtain_up():
		return
	if replaying():
		_draw_replay(_ui)
	else:
		_draw_choice(_ui)


## The briefing card's right edge (the choice sits over the map beside it).
func _card_right(sz: Vector2) -> float:
	if Ui.compact:
		return 12.0 + clampf(sz.x * 0.47, 330.0, 420.0)
	return 414.0


func _button(c: Control, r: Rect2, label: String, key: String, primary: bool, id: String, a: float) -> void:
	var hot := _hover == id
	if primary:
		Ui.glow(c, r, 10, Color(Gfx.GOLD, (0.22 if hot else 0.14) * a), 12.0)
		Ui.grad_rrect(c, r, Color(Ui.ACCENT_HI, a), Color(Gfx.GOLD, a), 12)
	else:
		Ui.rrect(c, r, Color(Ui.INK_1, (0.98 if hot else 0.9) * a), 12, Color(Gfx.GHOST_TINT, (0.95 if hot else 0.7) * a), 2.0)
	var ink: Color = Ui.ACCENT_INK if primary else Gfx.TEXT
	var fs := 17
	var lw := Gfx.text_w(Gfx.heading(), label, fs)
	var kw := 0.0
	var glyph := ""
	if key != "" and not (Touch.on and Touch.last):
		glyph = GameSettings.inst().menu_glyph(key) if key != "P" else ("D-PAD ←" if GameSettings.inst().using_pad else "P")
		kw = Ui.keycap_w(glyph, 12) + 10.0
	var icon_w := 26.0 if id == "replay" else 0.0
	var x := r.get_center().x - (lw + kw + icon_w) / 2.0
	if id == "replay":
		_rewind_icon(c, Vector2(x + 9, r.get_center().y), Color(Gfx.GHOST_TINT, a))
		x += icon_w
	if glyph != "":
		Ui.keycap(c, Vector2(x, r.get_center().y + 5), glyph, 12, a)
		x += kw
	c.draw_string(Gfx.heading(), Vector2(x, r.get_center().y + 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ink, a))
	_hits.append([r, id])


## A little rewind glyph: two arrowheads pointing back.
func _rewind_icon(c: Control, at: Vector2, col: Color) -> void:
	Ui.arrow_head(c, at + Vector2(-4, 0), PI, 6.0, col)
	Ui.arrow_head(c, at + Vector2(4, 0), PI, 6.0, col)


func _draw_choice(c: Control) -> void:
	var sz := c.size
	var since := Gfx.now() - _opened_at
	var a := Ui.ease_out(since / 0.25)
	var guide: bool = game.get("guide") != null and game.guide.active
	var x0 := _card_right(sz) + 22.0
	var w := minf(500.0, sz.x - x0 - 20.0)
	var h := 150.0 if not Ui.compact else 158.0
	var r := Rect2(x0 + (sz.x - x0 - 20.0 - w) / 2.0, (74.0 if not Ui.compact else 64.0) + (1.0 - a) * -10.0, w, h)
	Ui.rrect(c, r, Color(Ui.INK_1.darkened(0.12), a), Ui.R_LG)      # solid: nothing behind shows through
	Ui.panel(c, r, 1, a, Gfx.GHOST_TINT)
	var x := r.position.x + 22
	var loop_no: int = game.loop_no
	Ui.eyebrow(c, Vector2(x, r.position.y + 28), "LOOP %d SAVED  ·  WHAT NEXT?" % int(last.get("loop", loop_no - 1)), Color(Gfx.GHOST_TINT, a))
	var bh := 48.0 if not Ui.compact else 52.0
	var by := r.position.y + 42
	var gap := 12.0
	var bw := (r.size.x - 44 - gap) / 2.0
	_button(c, Rect2(x, by, bw, bh), "Rewind replay", "P", false, "replay", a)
	_button(c, Rect2(x + bw + gap, by, bw, bh), "Start loop %d" % loop_no, "ENTER", true, "start", a)
	# the countdown: a line that runs down, the seconds beside it
	var left: float = st["left"]
	var y := by + bh + 22
	var msg := ""
	if guide:
		msg = "Rewind replay shows the loop you just played. Start begins the next one."
	elif bool(st["fired"]) or left <= 0.0:
		msg = "Starting…"
	elif hold():
		msg = "Paused"
	else:
		msg = "Starting in %d" % ceili(left)
		if game.net.active:
			msg += "  ·  Anyone can choose"
	if not guide:
		Ui.meter(c, Rect2(x, y - 6, r.size.x - 44, 4), clampf(left / COUNT, 0.0, 1.0), Color(Gfx.GOLD, a), Color(1, 1, 1, 0.1 * a))
		y += 16
	c.draw_string(Gfx.font(), Vector2(x, y), Ui.fit(Gfx.font(), msg, 13, r.size.x - 44), HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		Color(Gfx.TEXT_DIM.lightened(0.2), a))


func _draw_replay(c: Control) -> void:
	var sz := c.size
	var v = game.local_view()
	var t: float = st["rt"]
	var ticks: float = float(last.get("ticks", 1))
	var now := Gfx.now()
	# a cold tape tint and edge glow: this is the past
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.1, 0.25, 0.5, 0.08))
	Ui.edge_glow(c, Rect2(Vector2.ZERO, sz), Color(Gfx.GHOST_TINT, 0.16), 0.14)
	# the routes so far, projected from the floor
	if v != null and v.cam != null:
		for b in last["bodies"]:
			var path: PackedVector2Array = b["path"]
			var col: Color = Gfx.PLAYER.get(b["player"], Gfx.TEXT)
			if bool(b["ghost"]):
				col = col.lerp(Gfx.GHOST_TINT, 0.35)
			var pts := PackedVector2Array()
			var upto := mini(int(t / TRACK_EVERY), path.size() - 1)
			var step := 3
			for k in range(0, upto + 1, step):
				var sp: Vector3 = v.to_screen(Heist3D.p3(path[k], 0.08))
				if sp.z > 0.0:
					pts.append(Vector2(sp.x, sp.y))
			if upto >= 0 and upto % step != 0:
				var sp2: Vector3 = v.to_screen(Heist3D.p3(path[upto], 0.08))
				if sp2.z > 0.0:
					pts.append(Vector2(sp2.x, sp2.y))
			if pts.size() >= 2:
				c.draw_polyline(pts, Color(col, 0.75), 2.5, not Ui.lite)
			if not pts.is_empty():
				c.draw_circle(pts[pts.size() - 1], 4.0, col)
	# the guards: a short trail behind each (the last ~2 s), the cat's in its own colour
	if v != null and v.cam != null:
		for gt in last.get("guards", []):
			var gp: PackedVector2Array = gt["p"]
			if gp.is_empty():
				continue
			var cat: bool = String(gt.get("type", "")) == "cat"
			var gcol: Color = Level.CAT_VIEW if cat else Gfx.DANGER.lightened(0.1)
			var upto := mini(int(t / TRACK_EVERY), gp.size() - 1)
			var pts := PackedVector2Array()
			for k in range(maxi(0, upto - 60), upto + 1, 3):
				var sp: Vector3 = v.to_screen(Heist3D.p3(gp[k], 0.08))
				if sp.z > 0.0:
					pts.append(Vector2(sp.x, sp.y))
			if not _scouted(gp[upto]):
				continue      # (only where the crew has scouted: the replay gives nothing away)
			var hp: Vector3 = v.to_screen(Heist3D.p3(gp[upto], 0.08))
			if hp.z > 0.0:
				pts.append(Vector2(hp.x, hp.y))
			if pts.size() >= 2:
				c.draw_polyline(pts, Color(gcol, 0.55), 2.0, not Ui.lite)
			if hp.z > 0.0:
				var chase := cat and int((gt["s"] as PackedByteArray)[upto]) == GuardTypes.G_POUNCE
				c.draw_circle(Vector2(hp.x, hp.y), 6.0 if chase else 4.5, Color(Ui.INK_1, 0.85))
				c.draw_circle(Vector2(hp.x, hp.y), 4.5 if chase else 3.2, gcol)
	# the key moments: a pop-up where each happened, as the playhead passes it
	var evs: Array = last.get("events", [])
	for i in evs.size():
		var e: Dictionary = evs[i]
		if float(e["tick"]) > t:
			continue
		if not _shown.has(i):
			_shown[i] = now
		var age: float = now - float(_shown[i])
		if age > EVENT_SHOW or e["pos"] == Vector2.INF or v == null or v.cam == null:
			continue
		var sp: Vector3 = v.to_screen(Heist3D.p3(e["pos"], 1.6))
		if sp.z < 0.0:
			continue
		var ka := Ui.ease_out(age / 0.18) * clampf((EVENT_SHOW - age) / 0.3, 0.0, 1.0)
		var p := Vector2(sp.x, sp.y - 18.0 * Ui.ease_out(age / 0.4))
		var s: String = Ui.fit(Gfx.bold(), String(e["text"]), 12, 260.0)
		Gfx.pill(c, p, s, 12, Color(Ui.INK_1, 0.92 * ka), Color(e["col"], ka), 8)
	# the banner and the scrubber
	var cx := sz.x / 2.0
	var top := 70.0 if not Ui.compact else 60.0
	var title := "REWIND REPLAY  ·  LOOP %d" % int(last.get("loop", 1))
	var spd := "×%d" % roundi(float(st["speed"]))
	var tw := maxf(Ui.eyebrow_w(title) + Ui.badge_w(spd, 11) + 64.0, 320.0)
	var tr := Rect2(cx - tw / 2.0, top, tw, 62)
	Ui.rrect(c, tr, Color(Ui.INK_1, 0.9), 14, Color(Gfx.GHOST_TINT, 0.6), 1.5)
	_rewind_icon(c, tr.position + Vector2(22, 22), Gfx.GHOST_TINT)
	Ui.eyebrow(c, tr.position + Vector2(40, 27), title, Gfx.GHOST_TINT)
	Ui.badge(c, Vector2(tr.end.x - 16 - Ui.badge_w(spd, 11) / 2.0, tr.position.y + 22), spd, Gfx.GOLD, 11, 8.0)
	var bar := Rect2(tr.position.x + 18, tr.position.y + 40, tr.size.x - 36, 6)
	Ui.rrect(c, bar, Color(1, 1, 1, 0.1), 3)
	Ui.rrect(c, Rect2(bar.position, Vector2(bar.size.x * clampf(t / ticks, 0.0, 1.0), bar.size.y)), Gfx.GHOST_TINT, 3)
	for e in evs:
		var ex: float = bar.position.x + bar.size.x * clampf(float(e["tick"]) / ticks, 0.0, 1.0)
		c.draw_rect(Rect2(ex - 1, bar.position.y - 3, 2, bar.size.y + 6), Color(e["col"], 0.9))
	var clock := "%s / %s" % [game.fmt_time(int(t)), game.fmt_time(int(ticks))]
	Gfx.text_c(c, Gfx.bold(), Vector2(cx, tr.end.y + 14), clock, 12, Color(Gfx.TEXT, 0.9))
	# skip: straight to the next loop (any player, for the whole crew), or back to the choice
	var bw := 260.0
	var bh := 48.0 if not Ui.compact else 52.0
	var br := Rect2(cx - bw / 2.0 + 66.0, sz.y - bh - (56.0 if not Ui.compact else 18.0), bw, bh)
	_button(c, br, "Skip to loop %d" % int(game.loop_no), "ENTER", true, "start", 1.0)
	var bk := Rect2(br.position.x - 132, br.position.y, 120, bh)
	_button(c, bk, "Back", "ESC", false, "back", 1.0)
	if int(st["by"]) >= 0 and game.net.active:
		var bi := int(st["by"])
		var nm := String(game.net.seat_name[bi]) if bi < game.net.seat_name.size() else ""
		if nm == "":
			nm = "Player %s" % Gfx.SEATS[clampi(bi, 0, 3)]
		Gfx.text_c(c, Gfx.font(), Vector2(cx, br.position.y - 14), "%s picked the replay" % nm, 12, Color(Gfx.TEXT_DIM.lightened(0.2), 0.9))
