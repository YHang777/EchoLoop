class_name Tutorial
extends Node
## The guided first heist ("Guide"): a small practice map that teaches one idea at a time,
## each step a short tip card with a bouncing "Here" arrow in the world (design_hud.gd draws
## them from beat(), through Onboarding.tutorial_beat):
##   1 Move      walk through the doorway
##   2 Sneak     a guard walks the hall: slip past behind his back
##   3 Key       pick up the key, open the locked door with it
##   4 Plate     the plate holds the vault door open only while someone stands on it: stand
##               on it and end the loop
##   5 Echo      next loop your echo repeats all of it and holds the plate for you
##   6 Vault     crack the safe, grab the bag, walk it out
## On first launch (after the story intro) the title asks "Play the guide" / "Skip". A "Skip
## tutorial" pill stays on screen all through it (Esc asks to skip too). The title's "Guide"
## row plays it again any time. Progression.guide_state remembers it (1 skipped, 2 finished);
## with --no-save nothing is written.
##
## Local, solo and outside the job list: the guide loads as job 0 with its own map (game.def_for),
## and its attempt is never settled or paid (no kit spent, no clears, no stars).

const DEF := {
	"name": "Guide: First job",
	"hint": "Intel: a practice vault. The guide walks you through it one step at a time.\nTake your time: the guard here only gets suspicious the first time he sees you.",
	"goal": "Get the $ LOOT out through the green EXIT",
	"theme": "bank",
	"signs": ["PRACTICE VAULT", "THIS WAY", "NO RUNNING", "SMILE! :)"],
	"loop_seconds": 60,
	"police_seconds": 45,
	"max_loops": 6,
	"grace": 1,
	"par": 2,
	"par_solo": 2,
	"map": [
		"##############################",
		"#.....#.........#.......#....#",
		"#.....#.........#.q.....#....#",
		"#.1...#.........#.......#..$.#",
		"#.....#.........#.......#....#",
		"#.2.............L.......v....#",
		"#.3...#.........#.......#....#",
		"#.4...#.........#.......#....#",
		"#.....#......K..#.......######",
		"#.....#.........#......X######",
		"#.....#.........#.......######",
		"##############################",
	],
	"legend": {
		"q": {"type": "plate", "ch": 1},
		"v": {"type": "door", "ch": 1},
	},
	"guards": [
		{"path": [[10, 1], [10, 10]], "speed": 1.0, "range": 3.0, "fov": 70.0, "smart": false},
	],
	"cameras": [],
}
const C_DOORWAY := Vector2i(6, 5)
const C_PAST := Vector2i(13, 5)
const C_KEY := Vector2i(13, 8)
const C_LOCK := Vector2i(16, 5)
const C_PLATE := Vector2i(18, 2)
const C_VAULT := Vector2i(24, 5)
const C_SAFE := Vector2i(27, 3)
const C_EXIT := Vector2i(23, 9)
const GUARD_X := 10.5           # tiles: past this line you are past the guard
const STEPS := ["move", "sneak", "key", "plate", "echo", "vault"]

var game
var active := false             # the guide is loaded and running
var just_done := false          # it was just finished (the win card says so)
var forced_ask := false         # screenshots: show the first-launch question even in a bot run
var asking := false             # the first-launch question is up
var stats := {"started": 0, "skipped": 0, "finished": 0, "asked": 0}
var _reached := {}              # step id -> true (once done, never asked again this run)
var _asked_session := false
var _ask_sel := 0               # 0 play, 1 skip
var _ask_at := -10.0
var _swallow_until := -10.0     # safety cap on the swallow below (a release that never comes)
var _swallow_idx := -1          # the finger that answered the question: its events stay here until it lifts
var _swallow_mouse := false     # ...and the mouse press / release made from it (or the clicking mouse's release)
var _layer: CanvasLayer
var _ui: Control
var _pill := Rect2()
var _ask_hits: Array = []
var _last_beat := {}


func _ready() -> void:
	name = "Tutorial"
	_layer = CanvasLayer.new()
	_layer.layer = 7
	add_child(_layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	_layer.add_child(_ui)


# ---------------------------------------------------------------- flow

func state() -> int:
	return int(game.prog.guide_state) if game != null and game.prog != null else 0


func _set_state(v: int) -> void:
	if game.prog == null or v <= int(game.prog.guide_state):
		return
	game.prog.guide_state = v
	game.prog.save()            # (never writes with --no-save / in tests: Progression.persist)


## Plays the guide (the title's "Guide" row, or "Play the guide" on first launch).
func start() -> void:
	asking = false
	active = true
	just_done = false
	_reached.clear()
	stats["started"] += 1
	game.title_msg = ""
	game._reset_ui()
	if game.net.active:
		game.net.leave()
	game.set_players(1)
	game.modes.use_standard()
	game.run_cmd("level", 0)    # job 0 + seed 0: def_for gives the guide's map while active


## Leaves the guide for the title. `mark`: remember it as skipped (unless already finished).
func skip(mark := true) -> void:
	asking = false
	var was := active
	active = false
	just_done = false
	stats["skipped"] += 1
	if mark:
		_set_state(1)
	if was:
		game._reset_ui()
		game.title_map_build = true
		game.load_level(0)          # the real first heist behind the title again
		game.title_map_build = false
		game.state = game.State.TITLE


## game.load_level (end): the guide's attempt is never settled or paid.
func on_loaded() -> void:
	just_done = false
	if active and game.prog != null:
		game.prog.attempt = {}


## game._win in the guide: done for good.
func on_win() -> void:
	stats["finished"] += 1
	_set_state(2)
	active = false
	just_done = true


func is_guide_level() -> bool:
	return game != null and game.level != null and String(game.level.def.get("name", "")) == DEF["name"]


# ---------------------------------------------------------------- steps

func _me() -> Actor:
	var v = game.local_view()
	return v.actor if v != null else null


func _plate_held_by_echo() -> bool:
	for a in game.ghosts:
		if a.cell() == C_PLATE and not a.cuffed:
			return true
	return false


func _item(kind: String) -> Dictionary:
	for it in game.level.items:
		if it["kind"] == kind:
			return it
	return {}


func _lock_open() -> bool:
	for lk in game.level.locks:
		if lk["cell"] == C_LOCK:
			return lk["open"]
	return true


func _step(id: String, text: String, cell := Vector2i(-1, -1)) -> Dictionary:
	return {"id": id, "text": text, "cell": cell, "loop": game.loop_no, "step": STEPS.find(id) + 1, "of": STEPS.size()}


## The step for the local player right now ({} for none). Plain words, one idea each.
func beat() -> Dictionary:
	if not active or game.level == null or not is_guide_level():
		return {}
	var gs := GameSettings.inst()
	var st: String = game.state_name()
	if st == "BRIEFING":
		if game.get("loop_choice") != null and game.loop_choice.is_open():
			return {}       # (the choice panel says it)
		if game.loop_no >= 2 and not game.recordings.is_empty():
			return _step("echo", "That was you. Your echo will do exactly the same again this loop. Press Enter to start.")
		return _step("move", "This is the plan screen: the map, the goal and your crew. Press Enter to start the loop.")
	if st != "PLAYING":
		return {}
	var me := _me()
	if me == null:
		return {}
	var mx := me.position.x / Level.TILE
	if not _reached.has("move"):
		if mx > C_DOORWAY.x + 0.6:
			_reached["move"] = true
		else:
			return _step("move", "Walk with %s. Head through the doorway." % gs.move_hint(), C_DOORWAY)
	var key := _item("key")
	var loot := _item("loot")
	var lock_open := _lock_open()
	var held = me.held
	var holding_key: bool = held != null and held["kind"] == "key"
	var echo_plate := _plate_held_by_echo()
	var replaying := false
	for g2 in game.ghosts:
		if not g2.cuffed and g2.frame_i < g2.frames.size():
			replaying = true
	if game.loop_no >= 2 and not echo_plate and replaying and not holding_key and _echo_will_plate() and _reached.has("sneak"):
		var e: Actor = game.ghosts[game.ghosts.size() - 1]
		return _step("echo", "That's your echo. It repeats everything you did last loop: it opens the door and holds the plate for you. Follow it.", e.cell())
	if not lock_open and not echo_plate:
		if not _reached.has("sneak") and not holding_key:
			if mx > GUARD_X:
				_reached["sneak"] = true
			else:
				return _step("sneak", "A guard walks this hall. Wait until his back is turned, then sneak past behind him. Walk, don't run: running is loud.", C_PAST)
		if holding_key:
			return _step("key", "Now carry the key to the locked door and press E.", C_LOCK)
		if not key.is_empty() and not key["gone"] and key["carrier"] == null:
			return _step("key", "Pick up the key: walk onto it and press E.", C_KEY)
	if not echo_plate:
		if me.cell() == C_PLATE:
			return _step("plate", "You can't hold the plate and walk through its door. Stay here and press %s to end the loop: your echo will take over." % gs.hint("p1_done"), C_PLATE)
		return _step("plate", "This plate holds the vault door open, but only while someone stands on it. Step on it.", C_PLATE)
	if not loot.is_empty() and loot["carrier"] == me:
		return _step("vault", "Walk the bag out through the green exit. Walking is fine: the police take a while.", C_EXIT)
	if not loot.is_empty() and loot["locked"]:
		if game.lockpick != null:
			return _step("vault", "Press E each time the pin lines up with the gap.", C_SAFE)
		return _step("vault", "Your echo holds the vault door for you. Go in and crack the safe: press E at it.", C_SAFE)
	if not loot.is_empty() and loot["carrier"] == null:
		return _step("vault", "The safe is open. Press E to grab the money bag. Taking it calls the police.", C_SAFE)
	return _step("vault", "Get the bag out through the green exit.", C_EXIT)


## Did the last loop's run (the newest echo) ever stand on the plate?
func _echo_will_plate() -> bool:
	for r in game.recordings:
		for p in (r["path"] as PackedVector2Array):
			if Level.cell_of(p) == C_PLATE:
				return true
	return false


# ---------------------------------------------------------------- first-launch question

func _want_ask() -> bool:
	if game == null or game.prog == null or asking or _asked_session:
		return false
	if not forced_ask and (game.test_mode or game.bot_driven or game.auto_net != "" or DisplayServer.get_name() == "headless"):
		return false
	if state() != 0 or game.state_name() != "TITLE" or game.intro != null:
		return false
	return not (game.settings_open or game.pause_open or not game.confirm.is_empty() or game.prog.ui_blocking()
		or (game.online_ui != null and game.online_ui.visible) or game.dealing != "")


func open_ask() -> void:
	asking = true
	_asked_session = true
	_ask_sel = 0
	_ask_at = Gfx.now()
	stats["asked"] += 1


func _answer(play: bool, by: InputEvent = null) -> void:
	asking = false
	# the finger's own release and Godot's mouse copy of it would land on the title row or job
	# card under the button once the question is gone: Skip picked the locked card under it, and
	# Solo then did nothing. Swallowed by event, not by time: the title's first frames can be
	# longer than any window (the release came after it), and a window ate the player's next tap
	_swallow_idx = by.index if by is InputEventScreenTouch else -1
	_swallow_mouse = by is InputEventScreenTouch or by is InputEventMouseButton
	_swallow_until = Gfx.now() + 3.0
	game._play_ui("button" if play else "guide_skip", -9.0 if play else 0.0, 1.3 if play else 1.0)
	if play:
		start()
	else:
		_set_state(1)


func _process(_d: float) -> void:
	if game == null:
		return
	if _want_ask():
		open_ask()
	if active and game.state_name() == "TITLE":
		skip(false)          # left through the pause menu: back to the real first heist
	if _ui != null:
		var vis := asking or (active and _pill_on())
		if _ui.visible != vis:
			_ui.visible = vis
		if vis:
			_ui.queue_redraw()


func _pill_on() -> bool:
	return active and game.state_name() in ["BRIEFING", "PLAYING", "REWIND", "FAILED", "WON"] and not _modal() \
		and not game.crew_beat_on()


func _modal() -> bool:
	return game.pause_open or game.settings_open or not game.confirm.is_empty() or game.intro != null \
		or (game.prog != null and game.prog.ui_blocking())


func _local(p: Vector2) -> Vector2:
	return _ui.get_global_transform_with_canvas().affine_inverse() * p


func _input(event: InputEvent) -> void:
	if game == null:
		return
	var vpt := get_viewport()
	if asking:
		_ask_input(event)
		vpt.set_input_as_handled()      # the question is modal
		return
	if _swallow(event):
		vpt.set_input_as_handled()
		return
	if not active or _modal():
		return
	var tap: bool = event is InputEventScreenTouch and event.pressed
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if (tap or click) and _pill.size.x > 0.0 and _pill.grow(6.0).has_point(_local(event.position)) and _pill_on():
		if not (click and Touch.on):    # (under touch the finger's own event does it)
			game._play_ui("guide_skip")
			skip()
		vpt.set_input_as_handled()
		return
	var esc: bool = (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE) \
		or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START)
	if esc and game.state_name() in ["BRIEFING", "PLAYING", "FAILED", "WON", "REWIND"] and game.lockpick == null and not game.keypad_open:
		if game.get("loop_choice") != null and game.loop_choice.replaying():
			return           # (Esc leaves the replay first)
		game.ask_confirm("Skip the guide?", "You can play it again any time from Guide on the title screen.", "Skip tutorial",
			func() -> void: skip())
		vpt.set_input_as_handled()


## The answering finger's (or click's) trailing events, until it lifts: true = keep it here.
func _swallow(event: InputEvent) -> bool:
	if _swallow_idx < 0 and not _swallow_mouse:
		return false
	if Gfx.now() > _swallow_until:
		_swallow_idx = -1
		_swallow_mouse = false
		return false
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) and event.index == _swallow_idx:
		if event is InputEventScreenTouch and not event.pressed:
			_swallow_idx = -1
		return true
	if event is InputEventMouse and _swallow_mouse:
		if event is InputEventMouseButton and not event.pressed:
			_swallow_mouse = false     # (the last of them: the next tap or click is the player's)
		return true
	return false


func _ask_input(event: InputEvent) -> void:
	var tap: bool = event is InputEventScreenTouch and event.pressed
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if tap or click or event is InputEventMouseMotion:
		var p := _local(event.position)
		for h in _ask_hits:
			if (h[0] as Rect2).grow(4.0).has_point(p):
				if event is InputEventMouseMotion:
					if not Touch.on:
						_ask_sel = int(h[1])
				elif not (click and Touch.on):
					_answer(int(h[1]) == 0, event)
				return
		return
	if not event.is_pressed() or event.is_echo():
		return
	var k := -1
	if event is InputEventKey:
		k = event.physical_keycode
	elif event is InputEventJoypadButton:
		k = {JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT,
			JOY_BUTTON_DPAD_UP: KEY_LEFT, JOY_BUTTON_DPAD_DOWN: KEY_RIGHT}.get(event.button_index, -1)
	if Gfx.now() - _ask_at < 0.35:
		return               # (a key still down from the intro)
	match k:
		KEY_LEFT, KEY_A, KEY_UP, KEY_W:
			_ask_sel = 0
		KEY_RIGHT, KEY_D, KEY_DOWN, KEY_S:
			_ask_sel = 1
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_answer(_ask_sel == 0)
		KEY_ESCAPE:
			_answer(false)


# ---------------------------------------------------------------- drawing

func _draw_ui() -> void:
	_pill = Rect2()
	_ask_hits.clear()
	var c := _ui
	if asking:
		_draw_ask(c)
		return
	if not _pill_on():
		return
	var sz := c.size
	var b := _last_beat_step()
	var f := Gfx.bold()
	var cap := "Skip tutorial"
	var key := "" if Touch.on and Touch.last else GameSettings.inst().menu_glyph("ESC")
	var kw := (Ui.keycap_w(key, 11) + 8.0) if key != "" else 0.0
	var step_s := ("Guide  ·  Step %d of %d" % [b, STEPS.size()]) if b > 0 else "Guide"
	var w := 24.0 + kw + Gfx.text_w(f, cap, 14) + 24.0
	var h := 44.0
	var y := 72.0
	var x := 20.0
	var briefing: bool = game.state_name() == "BRIEFING"
	# a phone in play: the touch layout's guide zone (the crew vote's place: the guide is solo),
	# clear of the stick, the buttons and the HUD's text (TouchLayout.hud_zones, touch_test)
	var zone: Rect2 = game.hud.touch_zones().get("guide", Rect2()) if Ui.compact and game.hud != null else Rect2()
	var stacked := false      # the counter as two short lines (step, dots) beside the pill
	if Ui.compact:
		y = 126.0
		x = 12.0 + Touch.insets()[0]
	if briefing:
		y = sz.y - 60.0 if not Ui.compact else 12.0
		x = sz.x - w - (20.0 if not Ui.compact else 210.0)     # (a phone: left of the haul box)
	elif zone.size.x > 0.0:
		step_s = ("Step %d of %d" % [b, STEPS.size()]) if b > 0 else "Guide"
		var row := zone_row(zone, b, kw)
		w = row[1].size.x
		h = row[1].size.y
		x = row[1].position.x
		y = row[1].position.y
		stacked = true
	_pill = Rect2(x, y, w, h)
	Ui.rrect(c, _pill, Color(Ui.INK_1, 0.88), h / 2.0, Color(1, 1, 1, 0.18), 1.0)
	var tx := _pill.position.x + 18.0
	if key != "":
		Ui.keycap(c, Vector2(tx, _pill.get_center().y + 5), key, 11, 0.95)
		tx += kw
	c.draw_string(f, Vector2(tx, _pill.get_center().y + 5), cap, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.TEXT)
	# the step counter beside it: where you are in the guide
	if stacked:
		var sx := _pill.end.x + 12.0
		c.draw_string(Gfx.font(), Vector2(sx, _pill.position.y + 13), step_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Gfx.TEXT, 0.9))
		for i in STEPS.size():
			c.draw_circle(Vector2(sx + 3.5 + i * 10, _pill.position.y + 25), 3.5 if i == b - 1 else 3.0,
				Color(Gfx.GOLD, 0.95) if i < b else Color(1, 1, 1, 0.22))
		return
	var sw := Gfx.text_w(Gfx.font(), step_s, 12)
	var dots_x := _pill.end.x + 14
	var dots_y := _pill.get_center().y
	if briefing:
		dots_x = _pill.position.x - sw - 18 - STEPS.size() * 12
		if Ui.compact:      # a phone: under the pill, clear of the briefing card (its stars)
			dots_x = _pill.position.x
			dots_y = _pill.end.y + 14.0
	c.draw_string(Gfx.font(), Vector2(dots_x, dots_y + 4), step_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT, 0.9))
	for i in STEPS.size():
		var dc := Vector2(dots_x + sw + 12 + i * 12, dots_y)
		var on := i < b
		c.draw_circle(dc, 3.5 if i == b - 1 else 3.0, Color(Gfx.GOLD, 0.95) if on else Color(1, 1, 1, 0.22))


## A phone in play: the guide's row in its touch zone, [the whole row, the Skip pill]: the pill,
## then the step and its dots as two short lines. `kw`: a keycap's width before the caption.
func zone_row(zone: Rect2, b: int, kw := 0.0) -> Array:
	var step_s := ("Step %d of %d" % [b, STEPS.size()]) if b > 0 else "Guide"
	var w := 18.0 + kw + Gfx.text_w(Gfx.bold(), "Skip tutorial", 14) + 18.0
	var total := w + 12.0 + maxf(Gfx.text_w(Gfx.font(), step_s, 11), STEPS.size() * 10.0)
	var x := roundf(zone.get_center().x - total / 2.0)
	return [Rect2(x, zone.position.y, total, zone.size.y), Rect2(x, zone.position.y, w, zone.size.y)]


func _last_beat_step() -> int:
	var b := beat()
	if not b.is_empty():
		_last_beat = b
	return int(_last_beat.get("step", 0))


func _draw_ask(c: Control) -> void:
	var sz := c.size
	var a := Ui.ease_out((Gfx.now() - _ask_at) / 0.3)
	Ui.scrim(c, Rect2(Vector2.ZERO, sz), 0.75 * a)
	var w := minf(520.0, sz.x - 40.0)
	var h := 236.0
	var r := Rect2(sz.x / 2.0 - w / 2.0, sz.y / 2.0 - h / 2.0 + (1.0 - a) * 14.0, w, h)
	Ui.panel(c, r, 1, a, Gfx.GOLD)
	var x := r.position.x + 32
	Ui.eyebrow(c, Vector2(x, r.position.y + 38), "NEW HERE?", Color(Gfx.GOLD, a))
	Ui.display(c, Vector2(x - 1, r.position.y + 76), "Play the guide?", 30, Color(Gfx.TEXT, a))
	c.draw_multiline_string(Gfx.font(), Vector2(x, r.position.y + 104),
		"A short practice heist that shows you the basics one step at a time: moving, sneaking, keys and plates, and your echoes. About three minutes.",
		HORIZONTAL_ALIGNMENT_LEFT, w - 64, 14, 3, Color(Gfx.TEXT_DIM.lightened(0.18), a))
	var bw := (w - 64 - 14) / 2.0
	var by := r.end.y - 70
	var labels := ["Play the guide", "Skip"]
	for i in 2:
		var br := Rect2(x + i * (bw + 14), by, bw, 48)
		var sel := i == _ask_sel
		if i == 0:
			Ui.glow(c, br, 10, Color(Gfx.GOLD, (0.22 if sel else 0.08) * a), 12.0)
			Ui.grad_rrect(c, br, Color(Ui.ACCENT_HI, a), Color(Gfx.GOLD, a), 12)
		else:
			Ui.rrect(c, br, Color(Ui.INK_1, a), 12, Color(1, 1, 1, (0.6 if sel else 0.2) * a), 2.0 if sel else 1.0)
		if sel and i == 0:
			Ui.rrect(c, br.grow(3), Color(0, 0, 0, 0), 14, Color(Gfx.GOLD, 0.8 * a), 2.0)
		var txt: String = labels[i]
		var key := "" if Touch.on and Touch.last else GameSettings.inst().menu_glyph("ENTER" if i == 0 else "ESC")
		var kw := (Ui.keycap_w(key, 12) + 10.0) if key != "" else 0.0
		var tw := Gfx.text_w(Gfx.heading(), txt, 17)
		var tx := br.get_center().x - (tw + kw) / 2.0
		if key != "":
			Ui.keycap(c, Vector2(tx, br.get_center().y + 5), key, 12, a)
		c.draw_string(Gfx.heading(), Vector2(tx + kw, br.get_center().y + 6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17,
			Color(Ui.ACCENT_INK if i == 0 else Gfx.TEXT, a))
		_ask_hits.append([br, i])
	Gfx.text_c(c, Gfx.font(), Vector2(r.get_center().x, r.end.y + 22), "You can play it later from Guide on the title screen.", 12,
		Color(Gfx.TEXT_DIM, 0.9 * a))
