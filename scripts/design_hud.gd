class_name DesignHud
extends Control
## Draw hooks for the design pass 2 rules, in the HUD's style:
##   - "?" / "!" speech bubbles over guards and cameras (Level.watch_stage): they pop up as the
##     stage changes, the "?" fills as suspicion builds, the "!" gives a little shake
##   - the sprint noise ring on the floor around anyone sprinting (Level.SPRINT_NOISE)
##   - a short stamina pill under the crosshair while it isn't full (Actor.stamina_k)
##   - the guided tutorial beat on training heist 1 (Onboarding.tutorial_beat): a tip card under
##     the top bar plus a bouncing "Here" marker over the spot it talks about
##   - the loop note ("Loop 1 saved as Echo A1") for a few seconds after a loop ends
## Visual only: reads the game's state, never writes it. Positions come through the player
## view's to_screen (the 3D view may render at a different size from the UI canvas).
## No glows or soft shadows here (the browser's draw budget on built-in GPUs).

var game
var _stage_at := {}      # watcher key -> [stage, when it changed]
var _beat_id := ""
var _beat_at := -10.0
# dealt jobs: a tip card the first time a laser, a camera or a keypad comes into sight (once
# per save: Progression.coach_seen "sight_<kind>", written with the next save, never with --no-save)
const SIGHT_TIPS := {
	"laser": "A laser beam. Touch it and the alarm goes: look for its switch, a plate or a breaker.",
	"camera": "A camera. Stay out of its cone while it sweeps, or blind it with a tape loop or its switch.",
	"keypad": "A keypad. Its code is split: half on a screen, half on a sticky note. Find both.",
	"cat": "A Night Cat. It only sees what moves: freeze while it looks your way. A Laser Pointer leads it off.",
}
## Sharp levels (Pro and up, Level.sharp): the first time you walk through a door left open
## (a guard would notice it), or a guard finds one, whichever comes first: how to shut it
## (Onboarding.COACH "door_shut", once per save, like the sight tips). Touch: the button's word.
const DOOR_TIP_TOUCH := "Close doors behind you. Guards notice doors left open. Tap Close to shut it."
const SIGHT_S := 7.0          # how long the tip stays up
const SIGHT_TILES := 7.0      # how near it must be
var _sight_kind := ""
var _sight_at := -100.0
var _sight_cell := Vector2i(-1, -1)
var _sight_guard := -1          # the tip is about a guard that walks (the night cat): the arrow follows it
var _sight_next := 0.0
var _sight_level := 0
var _door_in := Vector2i(-1, -1)     # the open doorway you stand in (the tip comes as you leave it)
var _door_level := 0


## Redraw budget (the browser on built-in GPUs): everything this layer shows is worked out in
## _process into small draw lists; the canvas is re-recorded only when one of them changes
## (a signature of rounded positions and alphas), never on a still frame. The tip card sits on
## its own child layer, so its text and panel are recorded once per tip, plus its 0.25 s fades.
var _tip_layer: Control
var _active := false
var _sig := 0
var _tip_sig := 0
var _rings: Array = []       # [PackedVector2Array, alpha]
var _bubbles: Array = []     # [screen point, stage, fill, scale, rot]
var _pill: Array = []        # [] or [rect, fill width, colour]
var _here_at: Array = []     # [] or [point, off screen, direction]
var _tips: Array = []        # [tag, text, alpha, y offset, id]
## Every tip card has a close (×) at its right: a click or tap hides it. A closed tutorial
## beat stays closed for that beat; a first-sight tip simply ends early.
var _closed := {}            # tip id -> true (this run)
var _close_hits: Array = []  # [Rect2 in _tip_layer space, id], as last drawn
var _tip_rects: Array = []   # [Rect2]: a phone's docked tip cards, as last drawn
var _dim := 0.0              # 0..1: a phone's docked tip card fades while a danger cue is under it


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)     # (anchors alone left it 0 x 0: the tip card sat off screen)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_layer = Control.new()
	_tip_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tip_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_layer.draw.connect(_draw_tips)
	add_child(_tip_layer)


var _odd := false
## The bottom of the tip stack as last drawn (canvas y; 0 = no tip): NetHud's held-seat banner sits under it.
static var tips_end := 0.0


func _process(_d: float) -> void:
	var on: bool = game != null and game.level != null and game.state_name() in ["PLAYING", "BRIEFING", "REWIND"]
	if on != _active:      # (only on a change: a debug hide while active stays hidden)
		_active = on
		visible = on
		_sig = 0
		_tip_sig = 0
	if not on or not visible:
		tips_end = 0.0
		return
	_odd = not _odd
	if OS.has_feature("web") and _odd:      # browser: worked out (and redrawn) at most 30 times a second
		return
	_collect(Gfx.now())
	if game.get("tablet_up") == true:
		_here_at = []      # (the "Here" arrow points into the 3D view: not over the tablet's map)
	if not _here_at.is_empty():
		var pr := watch_pill_rect()
		if pr.has_area() and _here_rect(_here_at[0], _here_at[1], _here_at[2]).intersects(pr):
			_here_at = []      # (over the "Being watched" / "Detected" pill: the danger cue wins)
	var s := hash([_rings, _bubbles, _pill, _here_at, size])
	if s != _sig:
		_sig = s
		queue_redraw()
	var lv_me = game.local_view().actor if game.has_method("local_view") else null
	_dim = move_toward(_dim, 1.0 if danger_under_tip() else 0.0, _d * 6.0)
	var ts := hash([_tips, size, _tip_push(), Input.mouse_mode, Touch.last, GameSettings.inst().using_pad, game.get("lockpick") != null,
		lv_me != null and lv_me.cuffed, cuff_strip(), _qa(_dim)])
	if ts != _tip_sig:
		_tip_sig = ts
		_tip_layer.queue_redraw()


## Rounded for the signature: half a pixel, 1/64 of alpha (a still scene hashes the same).
static func _q2(p: Vector2) -> Vector2:
	return (p * 2.0).round() / 2.0


static func _qa(a: float) -> float:
	return roundf(a * 64.0) / 64.0


## Works out what to draw this frame (read-only on the game, like the drawing).
func _collect(now: float) -> void:
	_rings.clear()
	_bubbles.clear()
	_pill = []
	_here_at = []
	_tips.clear()
	var lv: Level = game.level
	var v = _view()
	var playing: bool = game.state_name() == "PLAYING"
	if playing and v != null and v.get("cam") != null:
		var cam: Camera3D = v.cam
		# sprint noise rings (floor circles, projected); a steady alpha on built-in GPUs
		for a in game.ghosts + game.lives:
			if not a.sprinting or RushPvp.hidden(v.actor, a):
				continue
			var pts := PackedVector2Array()
			var ok := true
			for i in 33:
				var ang := TAU * i / 32.0
				var w3 := Heist3D.p3(a.position + Vector2.from_angle(ang) * Level.SPRINT_NOISE, 0.05)
				if cam.is_position_behind(w3):
					ok = false
					break
				pts.append(_q2(_screen(v, w3)))
			if ok:
				var k := 0.5 if Ui.lite else 0.5 + 0.5 * sin(now * 9.0)
				_rings.append([pts, _qa(0.25 + 0.2 * k)])
		# "?" / "!" bubbles over watchers
		var watchers: Array = []
		for i in lv.guards.size():
			if int(lv.guards[i].get("sleep_t", 0)) > 0 or GuardTypes.napping(lv, lv.guards[i]):
				continue      # (out cold or napping: his "Zzz" says it, an old "!" over it lies)
			watchers.append(["g%d" % i, lv.guards[i], Heist3D.p3(lv.guards[i]["pos"], 2.3)])
		for i in lv.cams.size():
			watchers.append(["c%d" % i, lv.cams[i], Heist3D.p3(lv.cams[i]["pos"], 2.0)])
		for w in watchers:
			var st := Level.watch_stage(w[1])
			var rec: Array = _stage_at.get(w[0], [0, -10.0])
			if st != int(rec[0]):
				rec = [st, now]
				_stage_at[w[0]] = rec
			if st == 0:
				continue
			var sp = _screen(v, w[2])
			if sp == null:
				continue
			sp.y = maxf(sp.y, v.rect.position.y + 100.0)      # (a guard right at you: under the bars and the compass)
			var age := now - float(rec[1])
			var alarm := st == 2
			var s := 1.0
			var rot := 0.0
			if not Ui.calm_motion:
				s = lerpf(0.4, 1.0, Ui.ease_out_back(age / 0.22, 3.0))
				if alarm and age < 0.5:
					rot = sin(age * 40.0) * 0.18 * (1.0 - age / 0.5)
				elif not alarm and not Ui.lite:
					sp.y += sin(now * 4.0) * 1.5      # a little bob while it wonders
			var fill := clampf(float(w[1].get("sus", 0.0)), 0.0, 1.0)
			_bubbles.append([_q2(sp), st, roundf(fill * 48.0) / 48.0, _qa(s), roundf(rot * 200.0) / 200.0])
		# stamina pill
		var me: Actor = v.actor
		if me != null and me.down == 0 and me.stamina < Actor.STAMINA_MAX and not game.get("keypad_open") == true:
			var c: Vector2 = v.rect.get_center()
			var r := Rect2(c.x - 50.0, c.y + 44.0, 100.0, 8.0)
			if game.level != null and game.level.rush and Touch.on:
				r.position.y = c.y + 6.0      # (over the prompts, which start at 18)
			if game.level != null and game.level.rush and not Touch.on and game.rush_ui._back_btn.has_area():
				var bb: Rect2 = game.rush_ui._back_btn      # (beside the round button: under the crosshair it lay on what you aimed at)
				r.position = Vector2(bb.end.x + 16.0, bb.get_center().y - 4.0)
			var fw := roundf(maxf(r.size.x * me.stamina_k(), 8.0))
			var col: Color = Gfx.DANGER.lightened(0.1) if me.winded else Color(0.95, 0.95, 0.9, 0.92)
			if me.winded and not Gfx.calm_fx:
				col.a = _qa(0.65 + 0.35 * sin(now * 10.0))      # winded: it blinks until you can sprint again
			_pill = [r, fw, col]
	# tutorial beat (training heist 1) and first-sight tips: tip cards under the top bar
	# (not over the pause menu or settings: the tips wait underneath)
	if game.get("keypad_open") == true:
		return      # (the cards and arrows lay over its screen)
	if game.get("pause_open") == true or game.get("settings_open") == true:
		_prompt_memo.clear()      # (keys may be rebound in there)
		return
	var cu = game.get("curtain")
	if cu != null and cu.is_up():
		return      # (the load curtain shows its own tip: one tip on screen at a time)
	if NetHud.card_up(game):
		return      # (watching a loop before our seat, catching up, reconnecting: nothing to act on, and the status card sits there)
	var beat := Onboarding.tutorial_beat(game)
	if not beat.is_empty():
		if String(beat["id"]) != _beat_id:
			_beat_id = String(beat["id"])
			_beat_at = now
		var bid := "beat:" + _beat_id
		if not _closed.has(bid):
			_tip_line("TIP", String(beat["text"]), _beat_at, INF, now, bid)
		var cell: Vector2i = beat.get("cell", Vector2i(-1, -1))
		if cell.x >= 0 and playing and v != null and not _closed.has(bid):
			_here_word = "Stand here" if beat.get("stand", false) else "Here"
			if v.actor != null:      # (behind a wall: the doorway on the way there)
				var key3 := [v.actor.cell(), cell, game.fog._door_sig() if game.fog != null else ""]
				if _way_key != key3:
					_way_key = key3
					_way_cell = VaultEntry.way(game.level, game.fog, key3[0], cell)
				if _way_cell != cell:
					_here_word = "This way"
					cell = _way_cell
			_here_at = _here_pos(v, cell, now, not _tips.is_empty(), Vector2.INF, 0.35 if _here_word == "Stand here" else 1.3)
			if v.actor != null:
				# you're there and the button hint is up: the arrow would only cover it
				if String(beat["id"]) != "beam" and Level.center(cell).distance_to(v.actor.position) < 1.8 * Level.TILE \
						and not game.level.interact_info(v.actor).is_empty():
					_here_at = []
				elif not _here_at[1] and _here_word != "Stand here":
					_here_at[0].y = minf(_here_at[0].y, v.rect.get_center().y + 14.0)     # (never down over the hint either)
	else:
		_beat_id = ""
		if playing and v != null and v.get("cam") != null:
			_sight_check(v, now)
			_door_check(v, now)
		if _sight_kind != "" and now - _sight_at < SIGHT_S and not _closed.has("sight:%s@%s" % [_sight_kind, _sight_at]):
			_tip_line("TIP", tip_text(_sight_kind), _sight_at, _sight_at + SIGHT_S, now, "sight:%s@%s" % [_sight_kind, _sight_at])
			if playing and v != null and now - _sight_at < SIGHT_S - 0.4:
				_here_word = "Here"
				_here_at = _here_pos(v, _sight_cell, now, not _tips.is_empty(), sight_spot())
	# (the loop note is in the feed, the rewind and the GO banner's echo chips: no second card)


func _tip_line(tag: String, txt: String, at: float, until: float, now: float, id := "") -> void:
	var a := Ui.ease_out((now - at) / 0.25)
	if until < INF:      # a timed tip fades out at its end
		a *= clampf((until - now) / 0.4, 0.0, 1.0)
	if a <= 0.0:
		return
	var dy := 0.0 if Ui.calm_motion else roundf((1.0 - a) * -10.0 * 2.0) / 2.0
	var key := txt + ("|pad" if GameSettings.inst().using_pad else "") + ("|touch" if Touch.last else "")
	if not _prompt_memo.has(key):
		_prompt_memo[key] = Ui.prompt(txt)
	_tips.append([tag, _prompt_memo[key], _qa(a), dy, id])     # (keys follow the bindings and the last device)


## A click or tap on a tip card's ×: the tip closes (and the input goes no further). The
## keyboard's H and a gamepad's B (free in a loop: PAD_CLOSE) close the top tip. A phone's
## fingers are TouchControls' first: it asks close_at before starting a stick or look finger.
func _input(event: InputEvent) -> void:
	if not visible or _close_hits.is_empty():
		return
	var key_ok: bool = game.state_name() in ["PLAYING", "REWIND"] and not modal_up(game)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H and key_ok:
		close_tip(String(_close_hits[0][1]))      # H: the top tip (a captured mouse can't click it)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index == PAD_CLOSE and key_ok and pad_close_free(game):
		close_tip(String(_close_hits[0][1]))      # B: the top tip
		get_viewport().set_input_as_handled()
		return
	var pos := Vector2(-1, -1)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
	elif event is InputEventScreenTouch and event.pressed:
		pos = event.position
	if pos.x < 0:
		return
	if close_at(pos):
		get_viewport().set_input_as_handled()


## A menu or a question is over the tip cards (pause, Settings, a "Skip the guide?" confirm):
## H, B, a click or a tap belong to it, never to the tip behind.
static func modal_up(g) -> bool:
	if g == null:
		return false
	var cf = g.get("confirm")
	return g.get("pause_open") == true or g.get("settings_open") == true or (cf != null and not cf.is_empty()) \
		or (g.has_method("esc_menu_open") and g.esc_menu_open())


## The gamepad button that closes the top tip in a loop: B does nothing else there (A uses, X
## throws, Y pings, the shoulders, triggers, sticks, Back, Start and the D-pad all have a job).
const PAD_CLOSE := JOY_BUTTON_B


## B closes a tip now: no lock-pick (B gives up) or keypad open, and not bound to an action.
static func pad_close_free(g) -> bool:
	if g == null or g.get("lockpick") != null or g.get("keypad_open") == true:
		return false
	var code := "jb:%d" % PAD_CLOSE
	for a in GameSettings.inst().binds:
		if code in GameSettings.inst().binds[a]:
			return false
	return true


## Closes the tip whose × is under `pos` (an input event's position, viewport space). True
## when one closed. (TouchControls calls it for a finger before anything else takes it.)
func close_at(pos: Vector2) -> bool:
	if not visible or _close_hits.is_empty() or modal_up(game):
		return false
	var lp := _tip_layer.get_global_transform_with_canvas().affine_inverse() * pos
	for h in _close_hits:
		if (h[0] as Rect2).has_point(lp):
			close_tip(String(h[1]))
			return true
	return false


## The tip cards' close rects in the root viewport's coordinates (what the web page's mouse look
## keeps off: a click on a × must not take the pointer, game.gd _web_look).
func close_rects() -> Array:
	var out: Array = []
	if not visible:
		return out
	var xf := _tip_layer.get_global_transform_with_canvas()
	for h in _close_hits:
		out.append(xf * (h[0] as Rect2))
	return out


func close_tip(id: String) -> void:
	if id == "":
		return
	_closed[id] = true
	_close_hits = _close_hits.filter(func(h): return h[1] != id)
	if game != null and game.has_method("_play_ui"):
		game._play_ui("ui_hover")
	_tip_sig = 0


var _prompt_memo := {}


func _draw() -> void:
	Gfx.font_context(get_instance_id())     # (its own shaped-text cache: Gfx.font_context)
	_draw_body()
	Gfx.font_context_end()


func _draw_body() -> void:
	for rg in _rings:
		draw_polyline(rg[0], Color(1.0, 0.85, 0.4, rg[1]), 2.0, not Ui.lite)
	for b in _bubbles:
		_bubble(b[0], b[1], b[2], b[3], b[4])
	if not _pill.is_empty():
		var r: Rect2 = _pill[0]
		Ui.rrect(self, r.grow(2.0), Color(Ui.INK_1, 0.75), 6.0)
		Ui.rrect(self, Rect2(r.position, Vector2(_pill[1], r.size.y)), _pill[2], 4.0)
	if not _here_at.is_empty():
		_here(_here_at[0], _here_at[1], _here_at[2])


## A phone docks its tip over the compass strip and the goal line: those wait while it's up
## (half a line peeking out from under the card reads as a mistake).
func under_tip(r: Rect2) -> bool:
	return Ui.compact and not _tips.is_empty() and _tip_rects.any(func(q): return (q as Rect2).intersects(r))


## Pixels to push the tip cards down by: under the "Rewind replay / Start" panel while it's up.
func _tip_push() -> float:
	var lc = game.get("loop_choice") if game != null else null
	var push: float = lc.tip_push() if lc != null else 0.0
	if game != null and game.level != null and game.level.rush and game.state_name() == "PLAYING":
		push += RushUi.TOP_H + (40.0 if Ui.compact else 0.0)      # (the Rush's money bar and pockets sit where the first tip would)
	return push


## The tip cards (their own layer: recorded once per tip and during its fades).
func _draw_tips() -> void:
	var font := Gfx.font()
	var y := 152.0     # (under the top bar and the objective plate)
	var maxw := minf(680.0, size.x - 240.0)
	var cx := size.x * 0.5
	if Ui.compact:      # a phone: narrower, three lines, under the crew vote, clear of the corner buttons
		maxw = clampf(size.x - 560.0, 240.0, 420.0)
		y = 196.0
		var gd = game.get("guide") if game != null else null
		if gd != null and gd.active and game.state_name() != "BRIEFING":
			y += 8.0      # (a little room under the guide's Skip pill in the vote zone, tutorial.gd)
		if game != null and game.state_name() == "BRIEFING":
			# the briefing card runs down the left (hud.gd _draw_briefing): the tip centres in
			# the room right of it, never over the card's Intel text
			var card_r := 12.0 + clampf(size.x * 0.47, 330.0, 420.0) + 16.0
			var room := size.x - 16.0 - card_r
			cx = card_r + room * 0.5
			maxw = clampf(room - 110.0, 160.0, 420.0)
			y = 96.0
			if gd != null and gd.active:
				y += 14.0      # (clear of the guide's step dots under its Skip pill, tutorial.gd)
	elif game != null and game.state_name() == "BRIEFING" and not game.replay_on() and not game.loop_choice_up() and game.get("modes") != null:
		# the desktop briefing: in the map's room right of the briefing card (its goal line), under
		# the Mastery card (its rows), never over either
		var mr: Rect2 = ModesHud.briefing_rect(game)
		var left := 414.0 + 20.0
		cx = (left + size.x - 20.0) * 0.5
		maxw = minf(maxw, size.x - 20.0 - left - 120.0)
		y = minf(mr.end.y + 34.0, size.y * 0.5)
	y += _tip_push()
	var lc = game.get("loop_choice") if game != null else null
	if lc != null:
		var area: Vector2 = lc.tip_area(size)
		if area.x > 0.0:
			cx = area.x
			maxw = minf(maxw, area.y)
	_close_hits.clear()
	_tip_rects.clear()
	tips_end = 0.0
	var spans: Array = []       # a phone in play: [from y, card bottom limit] to try, in order
	for ln in _tips:
		var txt: String = ln[1]
		var a: float = ln[2]
		var one := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var tw := minf(one, maxw)
		var two := one > maxw            # a long tip wraps onto a second line (never clipped)
		var ew := Ui.eyebrow_w(ln[0])
		var h := 58.0 if two else 38.0
		var nl := 2
		if Ui.compact and two:
			nl = clampi(ceili(one / maxw * 1.1), 2, 3)
			h = 38.0 + 20.0 * (nl - 1)
		var xw := 30.0 if String(ln[4]) != "" else 0.0      # the close button's room
		var in_loop0: bool = game.state_name() in ["PLAYING", "REWIND"]
		# a captured mouse can't click the ×: the key that closes it, said in words ("H Hide tip":
		# a bare H read as the briefing's "H Hideout")
		var hkey: bool = xw > 0.0 and not Touch.last and not GameSettings.inst().using_pad and in_loop0 \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if hkey:
			xw = Ui.key_hint_w("H", "Hide tip", 11) + 14.0
		var lcx := cx
		var fs := 15            # the tip's font size, and whether its TIP tag shows
		var tagged := true
		var docked := false
		if Ui.compact and Touch.on and game != null and game.state_name() == "PLAYING":
			# a phone in play: the card docks at the top, right under the top bar (over the
			# compass strip and the goal plate while it's up), so the middle of the screen, where
			# the guard, the cat, its dot and the "Here" arrow are, stays clear. It sits between
			# the corner buttons (Menu, View, the kit tiles...), in at most three lines. A small
			# screen whose top is all buttons: lower down, a smaller font, then no tag, then over
			# the stick ring's rim (never over its middle, where MOVE is written)
			if ln == _tips[0]:
				spans = phone_tip_spans()
			else:
				spans = [Vector2(y, spans[0].y)] if not spans.is_empty() else []
			var found := false
			var y_at := y      # (a second card: under the first)
			for span: Vector2 in spans:
				for pass_i: int in 4:
					var pfs: int = [15, 13, 13, 13][pass_i]
					var ptag: bool = pass_i < 2
					var plh: float = 20.0 if pfs == 15 else 17.0
					var pone := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, pfs).x
					var pad_w := (ew + 50.0 if ptag else 28.0) + xw
					var yy := span.x
					while not found and yy - 20.0 + 38.0 <= span.y:
						for k: int in [1, 2, 3]:
							var need: float = pone if k == 1 else pone / k * 1.15
							var hk: float = 38.0 + plh * (k - 1)
							if yy - 20.0 + hk > span.y:
								break
							var band := _free_band(yy - 20.0, yy - 20.0 + hk, pass_i == 3)
							var room := band.y - band.x - pad_w
							if room >= need:
								tw = pone if k == 1 else clampf(minf(room, maxw), need, room)
								nl = k
								h = hk
								lcx = clampf(cx, band.x + (tw + pad_w) * 0.5, band.y - (tw + pad_w) * 0.5)
								y = yy
								fs = pfs
								tagged = ptag
								found = true
								break
						yy += 4.0
					if found:
						break
				if found:
					spans = [span]
					break
			if not found and cuffed_me():
				break      # in cuffs and no room clear of the Cuffed card and the touch buttons: they wait
			if not found:
				y = y_at if ln != _tips[0] else phone_tip_top()
			a *= 1.0 - 0.88 * _dim      # a danger cue under it ("Being watched", a "?"): the cue wins
			docked = true
		if not tagged:
			ew = -22.0          # (no tag: the text starts at the card's left padding)
		var r2 := Rect2(lcx - (tw + ew + 50.0 + xw) * 0.5, y - 20.0 + float(ln[3]), tw + ew + 50.0 + xw, h)
		if docked:
			_tip_rects.append(r2)
		Ui.rrect(_tip_layer, r2, Color(Ui.INK_1, (0.98 if docked else 0.9) * a), 19.0, Color(Ui.ACCENT, 0.45 * a), 1.0)
		if xw > 0.0:
			var xc := Vector2(r2.end.x - 22.0, r2.position.y + 19.0)
			if not hkey:
				_tip_layer.draw_circle(xc, 11.0, Color(1, 1, 1, 0.1 * a))
			var xcol := Color(1, 1, 1, 0.75 * a)
			var in_loop: bool = game.state_name() in ["PLAYING", "REWIND"]
			if GameSettings.inst().using_pad and not Touch.last and in_loop and pad_close_free(game):
				# a gamepad: the button that closes it (B, or ○ on a PlayStation pad)
				var gl := GameSettings.inst().code_label("jb:%d" % PAD_CLOSE)
				Gfx.text_c(_tip_layer, Gfx.bold(), xc + Vector2(0, 4.5), gl, 13 if gl.length() == 1 else 10, xcol)
			elif Touch.last or GameSettings.inst().using_pad or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not in_loop:
				_tip_layer.draw_line(xc + Vector2(-4, -4), xc + Vector2(4, 4), xcol, 2.0, true)
				_tip_layer.draw_line(xc + Vector2(-4, 4), xc + Vector2(4, -4), xcol, 2.0, true)
			var hr := Rect2(xc - Vector2(19, 19), Vector2(38, 38))
			if hkey:
				var hw := Ui.key_hint_w("H", "Hide tip", 11)
				hr = Rect2(r2.end.x - hw - 18.0, r2.position.y + 4.0, hw + 14.0, 30.0)
				Ui.key_hint(_tip_layer, Vector2(hr.position.x + 4.0, r2.position.y + 19.0), "H", "Hide tip", 11, a)
			if Touch.on:
				hr = hr.grow(6.0)      # (a finger: at least 44 px)
			_close_hits.append([hr, ln[4]])
		var tag := Rect2(r2.position + Vector2(8, 8), Vector2(ew + 16.0, 22.0))
		if tagged:
			Ui.rrect(_tip_layer, tag, Color(Ui.ACCENT if ln[0] == "TIP" else Gfx.GHOST_TINT, 0.95 * a), 11.0)
			Ui.eyebrow(_tip_layer, tag.position + Vector2(8, 15.5), ln[0], Color(Ui.ACCENT_INK, a))
		_tip_layer.draw_multiline_string(font, Vector2(tag.end.x + 12.0, r2.position.y + 24.5 - (15 - fs) * 0.4), txt, HORIZONTAL_ALIGNMENT_LEFT,
			tw + 2.0, fs, nl, Color(1, 1, 1, 0.96 * a))
		tips_end = maxf(tips_end, r2.end.y)
		y += h + 8.0


## A phone in play: the first tip card's text line (its top 20 px higher), right under the top
## bar (Hud's LOOP / HAUL pills end at ~60 px).
const PHONE_DOCK_Y := 86.0
const PHONE_CUFFED_Y := 216.0     # (Hud's slim Cuffed strip ends at 190: the card's top 6 px under it)


## A phone in play: where the first tip card docks (under the top bar; in cuffs the top
## belongs to the Cuffed card, so the tips wait under its strip).
func phone_tip_top() -> float:
	return (PHONE_CUFFED_Y if cuffed_me() else PHONE_DOCK_Y) + float(_tip_push())


func cuffed_me() -> bool:
	var me = game.local_view().actor if game != null and game.has_method("local_view") else null
	return me != null and me.cuffed


## In cuffs: whether Hud's Cuffed card has shrunk to its slim strip yet (after 2.5 s), and the
## card's rect now (Hud._draw_view_overlay_slow), in this layer's space. [] when not cuffed.
func cuff_strip() -> Array:
	if not cuffed_me():
		return []
	var v = game.local_view()
	var hud = game.get("hud")
	var at: float = hud._cuffed_at if hud != null else -1.0
	var small: bool = at >= 0.0 and Gfx.now() - at > 2.5
	return [small, Hud.cuffed_rect(game, v.rect, small)]


## A phone in play: the stretches [from y, card bottom limit] the first tip card may dock in,
## tried in order. In cuffs: under the slim Cuffed strip, else above it (under the full card,
## else above it, while that's up); never over the touch buttons (_free_band), else it waits.
func phone_tip_spans() -> Array:
	var bottom := size.y - 30.0
	var cs := cuff_strip()
	if cs.is_empty():
		return [Vector2(phone_tip_top(), bottom)]
	var push := float(_tip_push())
	var cr: Rect2 = cs[1]
	if cs[0]:
		return [Vector2(cr.end.y + 26.0 + push, bottom), Vector2(PHONE_DOCK_Y + push, cr.position.y - 6.0)]
	var strip: Rect2 = Hud.cuffed_rect(game, game.local_view().rect, true)
	return [Vector2(maxf(cr.end.y, strip.end.y) + 26.0 + push, bottom),
		Vector2(cr.end.y + 26.0 + push, bottom), Vector2(PHONE_DOCK_Y + push, cr.position.y - 6.0)]


## A phone in play: a danger cue the docked tip card would cover: the "Being watched" /
## "Detected" pill over the crosshair, or a guard's "?" / "!" bubble under the card. The card
## then fades (_draw_tips): the cue wins.
func danger_under_tip() -> bool:
	if not (Ui.compact and Touch.on) or _tip_rects.is_empty() or game.level == null or game.state_name() != "PLAYING":
		return false
	var pr := watch_pill_rect()
	for r: Rect2 in _tip_rects:
		if pr.has_area() and r.grow(4.0).intersects(pr):
			return true
	for b in _bubbles:
		for r: Rect2 in _tip_rects:
			if r.grow(28.0).has_point(b[0]):
				return true
	return false


## A phone in play: the widest stretch [x0, x1] of the row y0..y1 that no on-screen touch
## button (nor the move stick's ring) reaches into, around the screen's middle.
func _free_band(y0: float, y1: float, rim_ok := false) -> Vector2:
	return band_of(touch_circles(game, size, rim_ok), size, y0, y1)


## The on-screen touch buttons and the move stick's ring, as [centre, radius] (none without
## touch controls). `rim_ok`: the stick's inner half only (its MOVE label).
static func touch_circles(game, sz: Vector2, rim_ok := false) -> Array:
	var circles: Array = []
	var tc = game.get("touch_ui") if game != null else null
	if tc == null:
		return circles
	for b in tc._buttons():
		circles.append([b[1], float(b[2])])
	var stk: Array = TouchLayout.stick(sz, TouchLayout.opts_from(GameSettings.inst()), Touch.insets())
	circles.append([stk[0], float(stk[1]) * (0.5 if rim_ok else 1.0)])     # (rim_ok: its MOVE label only)
	return circles


## The widest stretch [x0, x1] of the row y0..y1 that none of `circles` reaches into (8 px
## clear), around the screen's middle.
static func band_of(circles: Array, sz: Vector2, y0: float, y1: float) -> Vector2:
	var x0 := 8.0
	var x1 := sz.x - 8.0
	var mid := sz.x * 0.5
	for c in circles:
		var p: Vector2 = c[0]
		var r: float = c[1] + 8.0
		if p.y + r < y0 or p.y - r > y1:
			continue
		if p.x < mid:
			x0 = maxf(x0, p.x + r)
		else:
			x1 = minf(x1, p.x - r)
	return Vector2(x0, x1)


## True when nothing that blocks sight (a wall, a shut door, a crate) lies on the straight
## line from a to b (world px; the cells at both ends don't count). Read-only.
static func sight_clear(lv: Level, a: Vector2, b: Vector2) -> bool:
	var ca := Vector2i(floori(a.x / Level.TILE), floori(a.y / Level.TILE))
	var cb := Vector2i(floori(b.x / Level.TILE), floori(b.y / Level.TILE))
	var n := ceili(a.distance_to(b) / (Level.TILE * 0.25))
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		var c := Vector2i(floori(p.x / Level.TILE), floori(p.y / Level.TILE))
		if c != ca and c != cb and lv.blocks_sight(c):
			return false
	return true


func _view():
	return game.local_view() if game.has_method("local_view") else null


## World point -> UI canvas point; null when behind the camera.
func _screen(v, w3: Vector3):
	if v == null or v.get("cam") == null:
		return null
	var s: Vector3 = v.to_screen(w3)
	if s.z < 0.0:
		return null
	return Vector2(s.x, s.y)


## Dealt jobs: the first laser, camera, keypad or night cat that comes into clear sight (near, on
## screen, nothing between) raises its tip card, once per save. Checked 4 times a second.
func _sight_check(v, now: float) -> void:
	var lv: Level = game.level
	if lv.get_instance_id() != _sight_level:
		_sight_level = lv.get_instance_id()
		_sight_kind = ""
		_sight_guard = -1
	if now < _sight_next or (_sight_kind != "" and now - _sight_at < SIGHT_S):
		return
	_sight_next = now + 0.25
	var prog = game.prog
	var me: Actor = v.actor
	if prog == null or me == null or me.cuffed or not LevelGen.is_dealt(game.level_index):
		return
	var inner: Rect2 = v.rect.grow(-80.0)
	for kind in ["laser", "camera", "keypad", "cat"]:
		if prog.coach_seen.has("sight_" + kind):
			continue
		var spots: Array = []     # [world px, cell, height]
		match kind:
			"laser":
				for l in lv.lasers:
					if l.get("active", true):
						spots.append([Level.center(l["cell"]), l["cell"], 0.6])
			"camera":
				for c in lv.cams:
					var cp: Vector2 = c["pos"]
					spots.append([cp, Vector2i(floori(cp.x / Level.TILE), floori(cp.y / Level.TILE)), 1.8])
			"keypad":
				for k in lv.keypads:
					if not k.get("solved", false):
						spots.append([Level.center(k["cell"]), k["cell"], 1.2])
			"cat":
				if lv.has_cat:
					for gi in lv.guards.size():
						var gd: Dictionary = lv.guards[gi]
						if GuardTypes.is_cat(gd):
							spots.append([gd["pos"], Level.cell_of(gd["pos"]), 0.5, gi])
		for sp in spots:
			var wp: Vector2 = sp[0]
			if wp.distance_to(me.position) > SIGHT_TILES * Level.TILE:
				continue
			var sc: Vector3 = v.to_screen(Heist3D.p3(wp, sp[2]))
			if sc.z < 0.0 or not inner.has_point(Vector2(sc.x, sc.y)) or not sight_clear(lv, me.position, wp):
				continue
			prog.coach_seen["sight_" + kind] = true
			_sight_kind = kind
			_sight_at = now
			_sight_cell = sp[1]
			_sight_guard = int(sp[3]) if sp.size() > 3 else -1
			return


## A first-time tip's words: a sight tip, or the door one (its touch wording on a phone).
static func tip_text(kind: String) -> String:
	if kind == "door_shut":
		return DOOR_TIP_TOUCH if Touch.on and Touch.last else String(Onboarding.COACH["door_shut"]["rule"])
	return String(SIGHT_TIPS.get(kind, ""))


## Sharp levels: the door tip (see DOOR_TIP_TOUCH), once per save. Every frame it runs (cheap:
## a few doors), read-only on the sim. Waits while another tip is up.
func _door_check(v, now: float) -> void:
	var lv: Level = game.level
	if lv.get_instance_id() != _door_level:
		_door_level = lv.get_instance_id()
		_door_in = Vector2i(-1, -1)
	var prog = game.prog
	if not lv.sharp or prog == null or prog.coach_seen.has("door_shut") or (_sight_kind != "" and now - _sight_at < SIGHT_S):
		return
	var me: Actor = v.actor
	if me == null or me.cuffed or me.is_ghost:
		return
	var at := Vector2i(-1, -1)
	for mk in lv.marks:      # a guard found a door left open (guards/guard_smarts.gd evidence)
		if String(mk.get("kind", "")) in ["door", "vault"]:
			at = Level.cell_of(mk["pos"])
			break
	if at.x < 0:
		var c: Vector2i = me.cell()
		var open_here := false
		for dr in lv.doors:
			if dr["cell"] == c and not dr.get("open0", false) and GuardSmarts.persist_open(lv, dr):
				open_here = true
		for lk in lv.locks:
			if lk["cell"] == c and lk["open"]:
				open_here = true
		if open_here:
			_door_in = c
		elif _door_in.x >= 0 and c != _door_in:
			at = _door_in          # through it and out the other side: it stays open behind you
			_door_in = Vector2i(-1, -1)
	if at.x < 0:
		return
	prog.coach_seen["door_shut"] = true
	_sight_kind = "door_shut"
	_sight_at = now
	_sight_cell = at
	_sight_guard = -1


## A speech bubble over a watcher: "?" (amber, round, fills with suspicion) or "!" (red, a
## spiky burst that shakes). The shape tells them apart as well as the colour and the mark
## (colour-blind players: a round thought vs a jagged shout).
func _bubble(p: Vector2, st: int, fill: float, s: float, rot: float) -> void:
	var alarm := st == 2
	var col: Color = Gfx.DANGER if alarm else Color(1.0, 0.82, 0.3)
	draw_set_transform(p, rot, Vector2(s, s))
	var rr := 15.0
	var ink := Color(Ui.INK_1, 0.92)
	if alarm:
		# a ten-point burst: dark rim, red face (one polygon each, same cost as the circles)
		draw_colored_polygon(Ui.burst_pts(rr + 4.0, rr - 1.0), ink)
		draw_colored_polygon(Ui.burst_pts(rr + 1.5, rr - 3.5), col)
		draw_colored_polygon(PackedVector2Array([Vector2(-5, rr - 2), Vector2(5, rr - 2), Vector2(0, rr + 8)]), ink)
	else:
		# the tail points down at the watcher
		draw_colored_polygon(PackedVector2Array([Vector2(-6, rr - 4), Vector2(6, rr - 4), Vector2(0, rr + 7)]), ink)
		draw_circle(Vector2.ZERO, rr, ink)
		if fill > 0.0:
			draw_arc(Vector2.ZERO, rr - 1.5, -PI / 2, -PI / 2 + TAU * fill, 24, col, 3.0, not Ui.lite)
		draw_arc(Vector2.ZERO, rr, 0, TAU, 28, Color(col, 0.55), 1.2, not Ui.lite)
	var txt := "!" if alarm else "?"
	Gfx.text_c(self, Gfx.display(), Vector2(0, 0.5), txt, 22, Color.WHITE if alarm else col)
	draw_set_transform(Vector2.ZERO)


## Where the "Here" marker goes: [point, off screen, direction from the view centre], the
## point clamped inside the view when the spot is off screen or behind you.
## Where the first-sight tip's "Here" arrow points (world px): the spot it was raised for, or,
## for a guard that walks (the night cat), where that guard is now.
func sight_spot() -> Vector2:
	var lv: Level = game.level if game != null else null
	if _sight_guard >= 0 and lv != null and _sight_guard < lv.guards.size():
		return lv.guards[_sight_guard]["pos"]
	var me = game.local_view().actor if lv != null and game.has_method("local_view") and game.local_view() != null else null
	return VaultEntry.face(lv, _sight_cell, me.position) if me != null else Level.center(_sight_cell)


func _here_pos(v, cell: Vector2i, now: float, under_tip := false, at := Vector2.INF, lift := 1.3) -> Array:
	# (over a walking guard, the night cat: just over its head, ~0.5 m tall; a spot: 1.3 m)
	var w3 := Heist3D.p3(VaultEntry.face(game.level, cell, v.actor.position) if at == Vector2.INF and v.get("actor") != null else (Level.center(cell) if at == Vector2.INF else at), lift if at == Vector2.INF or _sight_guard < 0 else 0.8)
	var s: Vector3 = v.to_screen(w3)
	var vr: Rect2 = v.rect
	var inner := vr.grow(-70.0)
	inner.position.y += 60.0
	inner.size.y -= 150.0
	if under_tip:     # (never under the tip card: its "Here" label sits 40 px over the spot)
		var top := (tips_end if tips_end > 0.0 else 152.0 + 58.0) + 44.0 - inner.position.y
		if top > 0.0:
			inner.position.y += top
			inner.size.y -= top
	# (a short phone screen, 360 px tall, under the tip card: nothing left; never a negative rect)
	inner.size = inner.size.max(Vector2(2.0, 2.0))
	var p := Vector2(s.x, s.y)
	if s.z < 0.0:
		p = vr.get_center() + (vr.get_center() - p).normalized() * 4000.0
	var off := not inner.has_point(p)
	var dir := Vector2.ZERO
	if off:
		var d := p - inner.get_center()
		var k := minf(absf(inner.size.x / 2.0 / maxf(absf(d.x), 0.001)), absf(inner.size.y / 2.0 / maxf(absf(d.y), 0.001)))
		var tp := p
		p = inner.get_center() + d * minf(k, 1.0)
		# from the clamped spot toward the target: a target over the screen's middle but above the
		# room left under a tip card (a short phone) gets an arrow pointing up at it, its label below
		if tp.distance_to(p) > 1.0:
			dir = (tp - p).normalized()
	if dir == Vector2.ZERO:
		dir = (p - vr.get_center()).normalized()
	if off:      # (a phone: never under a button; further in until its label is clear of them all)
		var circles := touch_circles(game, vr.size)
		var step := -12.0 if p.x > vr.get_center().x else 12.0
		for i in 30:
			var box := Rect2(p - Vector2(130, 24), Vector2(160, 48)) if step < 0.0 else Rect2(p - Vector2(30, 24), Vector2(160, 48))
			if not circles.any(func(q): return box.grow(float(q[1])).has_point(q[0])):
				break
			p.x += step
	if not off and not Ui.calm_motion and not Ui.lite:     # (built-in GPUs: still, so a still view never redraws)
		p.y += absf(sin(now * 3.2)) * -8.0
	return [_q2(p), off, (dir * 64.0).round() / 64.0]


## Where Hud draws the "Being watched" / "Detected" pill (over the crosshair, Hud
## _draw_view_overlay_fast) while someone watches the local player, with a margin; else empty.
func watch_pill_rect() -> Rect2:
	if game == null or game.level == null or not game.has_method("local_view"):
		return Rect2()
	var v = game.local_view()
	var me = v.actor
	if me == null:
		return Rect2()
	for d in game.level.guards + game.level.cams:
		if d.get("watching") == me and float(d.get("sus", 0.0)) > 0.0:
			var c: Vector2 = v.rect.get_center()
			return Rect2(c.x - 64.0, c.y - 46.0 - 14.0, 128.0, 28.0)
	return Rect2()


## The "Here" marker's label and chevron (_here), for overlap checks.
static func _here_rect(p: Vector2, off: bool, dir: Vector2) -> Rect2:
	if off:
		return Rect2(p - dir * 28.0 - Vector2(24, 11), Vector2(48, 22)).merge(Rect2(p - Vector2(9, 9), Vector2(18, 18)))
	return Rect2(p + Vector2(-24, -40), Vector2(48, 40))


## The tutorial's "Here" marker: a mint chevron bouncing over the cell the tip talks about.
var _here_word := "Here"
var _way_key: Array = []
var _way_cell := Vector2i(-1, -1)


func _here(p: Vector2, off: bool, dir: Vector2) -> void:
	var hw := Gfx.text_w(Gfx.bold(), _here_word, 12) / 2.0 + 11.0
	var col := Color(0.42, 1.0, 0.82)        # Art.INTERACT (mint): co-op devices and plates
	if off:
		Ui.arrow_head(self, p + dir * 4.0, dir.angle(), 9.0, col)
		var lc := p - dir * (28.0 + (hw - 24.0) * absf(dir.x))
		Ui.rrect(self, Rect2(lc - Vector2(hw, 11), Vector2(hw * 2.0, 22)), Color(Ui.INK_1, 0.85), 11.0, Color(col, 0.6), 1.0)
		Gfx.text_c(self, Gfx.bold(), lc, _here_word, 12, col)
		return
	var q := p
	draw_colored_polygon(PackedVector2Array([q + Vector2(-11, -12), q + Vector2(11, -12), q]), Color(0, 0, 0, 0.35))
	draw_colored_polygon(PackedVector2Array([q + Vector2(-10, -14), q + Vector2(10, -14), q + Vector2(0, -2)]), col)
	var lr := Rect2(q + Vector2(-hw, -40), Vector2(hw * 2.0, 22))
	Ui.rrect(self, lr, Color(Ui.INK_1, 0.85), 11.0, Color(col, 0.6), 1.0)
	Gfx.text_c(self, Gfx.bold(), lr.get_center(), _here_word, 12, col)
