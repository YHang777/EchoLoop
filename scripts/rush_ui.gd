class_name RushUi
extends Control
## The Rush's own screens (rush.gd): the power draft before each loop, the money goal and the
## "flattened" card in play, the result. Draws and takes input only; the rules are in Rush.

const TOP_H := 92.0             # room its bar and pockets take under the compass (the tip cards go below)

var game
var sel := 0
var _again := Rect2()           # the result's "Rob it again"
var _prev := Rect2()            # before loop 1: the building before / after this one
var _next := Rect2()
const FINALE := 8.2            # s: the win, then the winning round once more, on the plan
const CHEER := 1.5             # s of it: the room you won in, with the good news over it
var finale_at := -100.0         # when it began (it runs until FINALE later, or a key)
var _replay := -1               # the tick the plan shows, -1: the whole loop
var _bodies_memo: Array = []
var _last_sum := 0
var _redo := Rect2()            # "play it again" and "Menu": a tap works too
var _menu := Rect2()
var paid := {}                 # what this run paid (Progression.on_rush)
var redo_left := 1              # one loop per run may be played again
var _holds: Array = []
var _holds_key := ""
var _cards: Array = []          # [power, Rect2]
var _shown := -1                # loop the draft was opened for
var _opened := 0.0
var _haul := 0
var _haul_at := -10.0
var _lvl := 1
var _lvl_at := -10.0
var _was_ready := false
var _ready_at := -10.0
var _back_at := -10.0
var _back_btn := Rect2()        # the touch button
var _cage: Node3D = null        # bars round the cell
var _mark: Node3D = null        # where a rewind would take you
var _seen_cd := 0
var voted_at := -10.0           # ...and the vote went in: a third quick press would take it back
var give_at := -10.0            # G was pressed once: again to give up
var _mode := Rect2()            # before the first round: who guards
var _fx: Node3D = null
var _bombs: Array = []
var _booms: Array = []
var _slit := false            # the dark round the gap under a bin's lid is up
static var _bin_told := 0.0    # s the hint about bins has been up
var _brought := {}              # who has brought how much: more than that, and it flies into the van
var _podium: SubViewport = null      # the raccoons beside the result (rush_podium.gd)
var _podium_used := false


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func on() -> bool:
	return game != null and game.level != null and game.level.rush


## Do players guard, and does the local one this round?
func pvp() -> bool:
	return game != null and not game.rush_match.is_empty()


func guard() -> bool:
	return pvp() and seat() in game.rush_cops()


## The only thief (1 against 1): picks the cell's lock alone, like when playing alone.
func lone() -> bool:
	return game.lives.filter(func(a): return not a.cop).size() == 1


func flip_mode() -> void:
	if can_switch() and game.players.size() > 1:
		var b := Rush.building_of(game.level_seed)
		game._play_ui("ui_toggle")
		game.net.request("level", Rush.JOB | ((Rush.seed_for(b) if pvp() else RushPvp.seed_for(b, 0)) << 8))


func drafting() -> bool:
	return on() and game.state_name() == "BRIEFING" and not game.pause_open and not game.settings_open


func offer() -> Array:
	return Rush.offer_for(game.level_seed, game.loop_no, seat(), game.recordings)


## The local player's seat, and how an echo is called: "2" alone, "B2" in a crew.
func seat() -> String:
	return Gfx.SEATS[game.net.local_idx]


func heist() -> bool:
	return game.level != null and RushHeist.on(game.level)


func _thieves() -> int:
	return game.players.size() - game.rush_cops().size()


func crew() -> bool:
	return game.players.size() > 1 or game.recordings.any(func(r): return r["player"] != "A")


func who(tag: String) -> String:
	return tag if crew() else tag.substr(1)


func seat_label(p: String) -> String:
	if p == seat():
		return "You"
	var n: String = game.net.name_of(p)
	return n if n != "" else "Player " + p


func pick(i: int) -> void:
	if guard():
		return
	var o := offer()
	sel = clampi(i, 0, o.size() - 1)
	game._play_ui("button")
	game.net.request("pick", Gfx.SEATS.find(seat()) | (Rush.POWERS.keys().find(o[sel]) << 3))


func _process(_d: float) -> void:
	if _in_slit() != _slit:
		_slit = not _slit
		game.hud.queue_redraw()
	if _podium != null:      # (it only costs something while the page shows it)
		var show := _podium_used and is_visible_in_tree()
		_podium.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show else SubViewport.UPDATE_DISABLED
		if show:
			_podium.step(_d)
		elif not on() or game.state_name() not in ["WON", "OUT_OF_TURNS"]:
			_podium.queue_free()
			_podium = null
		_podium_used = false
	visible = game != null and on() and not game.pause_open and not game.settings_open \
		and not (game.prog != null and game.prog.ui_blocking())      # (the hideout opened underneath the result page)
	if visible:
		queue_redraw()
	if on():
		_world()
		var who_sees: Actor = game.local_view().actor
		for a in game.lives:      # (the tablet's dots: never the other side)
			if is_instance_valid(a):
				a.visible = not RushPvp.hidden(who_sees, a, true)


func _input(event: InputEvent) -> void:
	if game == null or game.test_mode:
		return
	if game.state_name() == "TITLE" and not game.net.active and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_R and game.intro == null and not game.settings_open and (game.prog == null or game.prog.hideout == null or not game.prog.hideout.visible):
		start()
		get_viewport().set_input_as_handled()
		return
	if on() and visible and game.state_name() == "PLAYING" and event.is_pressed() and not event.is_echo():
		var hit_back: bool = (event is InputEventKey and event.physical_keycode == KEY_R) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_LEFT_SHOULDER)
		if event is InputEventScreenTouch:
			hit_back = _back_btn.has_point(game.hud.get_global_transform_with_canvas().affine_inverse() * event.position)
		if hit_back:
			game._pending_bits |= Actor.THROW if guard() and event is InputEventScreenTouch else 0 if guard() else Actor.CRACK      # (the Rush's rewind rides on the lock puzzle's bit)
			get_viewport().set_input_as_handled()
			return
	if finale_on() and visible and Gfx.now() - finale_at > 0.6 and event.is_pressed() and not event.is_echo() \
			and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		finale_at = -100.0
		get_viewport().set_input_as_handled()
		return
	if visible and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var at: Vector2 = game.hud.get_global_transform_with_canvas().affine_inverse() * event.position
		var hit := true
		if _again.has_point(at):
			again()
		elif _mode.has_point(at):
			flip_mode()
		elif _prev.has_point(at) or _next.has_point(at):
			step(-1 if _prev.has_point(at) else 1)
		elif _redo.has_point(at):
			if redo_left > 0 and not game.recordings.is_empty():
				game.net.request("undo")
		elif _menu.has_point(at):
			game.open_pause()
		else:
			hit = false
		if hit:
			get_viewport().set_input_as_handled()
			return
	if on() and visible and ((event is InputEventKey and event.pressed and event.physical_keycode == KEY_BACKSPACE) \
			or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X)) \
			and game.state_name() in ["BRIEFING", "OUT_OF_TURNS"]:
		if not event.is_echo() and redo_left > 0 and not game.recordings.is_empty():
			game.net.request("undo")
		get_viewport().set_input_as_handled()
		return
	if on() and visible and game.state_name() in ["WON", "OUT_OF_TURNS"] and game._menu_key(event) in [KEY_R, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		again()
		get_viewport().set_input_as_handled()
		return
	if not drafting() or Gfx.now() - _opened < 0.25:
		return
	if (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventJoypadButton and event.pressed):
		var k: int = game._menu_key(event)
		if k in [KEY_1, KEY_2, KEY_3]:
			pick(k - KEY_1)
		elif k in [KEY_UP, KEY_DOWN, KEY_W, KEY_S] and can_switch():
			step(1 if k in [KEY_DOWN, KEY_S] else -1)
		elif k == KEY_V:
			flip_mode()
		elif k in [KEY_A, KEY_LEFT]:
			sel = posmod(sel - 1, 3)
		elif k in [KEY_D, KEY_RIGHT]:
			sel = posmod(sel + 1, 3)
		elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			pick(sel)
		else:
			return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = game.hud.get_global_transform_with_canvas().affine_inverse() * event.position
		for i in _cards.size() if not guard() else 0:
			if (_cards[i][1] as Rect2).has_point(p):
				pick(i)
		get_viewport().set_input_as_handled()


## The result's button: the same place again, or after a win the next one.
func again() -> void:
	if pvp() and not RushPvp.final(game.rush_match):
		game.net.request("level", Rush.JOB | (RushPvp.seed_for(Rush.building_of(game.level_seed), int(game.rush_match["round"]) + 1) << 8))
		return
	if pvp():
		start(Rush.building_of(game.level_seed) + 1)
		return
	start(Rush.building_of(game.level_seed) + (1 if game.state_name() == "WON" else 0))


func again_text() -> String:
	if pvp():
		return "New match" if RushPvp.final(game.rush_match) else "Next round: sides swap"
	if game.state_name() != "WON":
		return "Rob it again"
	return "Next: %s" % Rush.BUILDINGS[posmod(Rush.building_of(game.level_seed) + 1, Rush.BUILDINGS.size())]["name"]


## The run is over: paid once (playing the last loop again pays only what it adds).
func settle(won: bool) -> void:
	if game.prog != null:
		paid = game.prog.on_rush(game, won, paid)


## One bad loop per run may be thrown away (an echo's mistake used to stay for good): the
## "undo" command, so on every PC of a crew.
func redo() -> void:
	if redo_left <= 0 or game.recordings.is_empty():
		return
	redo_left -= 1
	game.loop_no = int(game.recordings.back()["loop"])
	game.recordings = game.recordings.filter(func(r): return int(r["loop"]) != game.loop_no)
	game.rush_picks.clear()
	game._play_ui("button")
	game._show_briefing()


func holds() -> Array:
	var key := "%d %d %d" % [game.level.get_instance_id(), game.recordings.size(), game.loop_no]
	if key != _holds_key:
		_holds_key = key
		_holds = Rush.holds(game.level, game.recordings)
	return _holds


## The first lesson, in a real building (the first-launch question and the title's Guide row): one hint at a
## time, where the hints always are. It is over when you have done it all, or when you leave.
const LOCKED := Color(0.93, 0.5, 0.28)      # (a locked door on the plan: not the gold of gold bars)
var lesson := -1
var _lesson_at := 0.0

func learn() -> void:
	game.title_msg = ""
	game._reset_ui()
	if game.net.active:
		game.net.leave()
	start(0)
	lesson = 0


func _lesson_step(me: Actor) -> void:
	if lesson < 0:
		return
	if pvp() or heist() or game.state_name() == "TITLE":
		lesson = -1
		return
	if me == null or game.state_name() != "PLAYING":
		return
	var was := lesson
	if lesson == 0 and (Rush.loaded(me) or game.level.haul > 0):
		lesson = 1
	if lesson == 1 and game.level.haul > 0:
		lesson = 2
	if lesson == 2 and me.rewinds > 0:
		lesson = 3
	if lesson >= 3 and Gfx.now() - _lesson_at > 9.0 and was == lesson:
		lesson += 1
	if lesson != was:
		_lesson_at = Gfx.now()
		game._play_ui("button", -9.0, 1.3)
	if lesson > 4:
		lesson = -1
		game.guide._set_state(2)


func lesson_text() -> String:
	var gs := GameSettings.inst()
	var use := "USE" if Touch.on else gs.hint("p1_use")
	var back := "REWIND" if Touch.on else back_key()
	var throw := "THROW" if Touch.on else gs.hint("p1_throw")
	match lesson:
		0: return "1 of 4:  Find loot. Walk over a jewel, or press %s at a gold bar" % use
		1: return "2 of 4:  Bring it to your van. Follow the green marker"
		2: return "3 of 4:  Press %s. You jump back to where you were 4 seconds ago" % back if Rush.can_rewind(game.local_view().actor) else "3 of 4:  Your rewind is loading. Walk around for a moment"
		3: return "4 of 4:  Grabbed by a guard? Press %s at once. %s shoves one over" % [back, throw]
		4: return "That's all you need. Fill the van!"
	return ""


func start(building := -1) -> void:
	if not game.net.active:
		game.set_players(1)
	if not game.net.active or game.net.is_host:
		game.modes.use_standard()
	game.net.request("level", game.level_arg(Rush.JOB) if building < 0 else Rush.JOB | ((RushPvp.seed_for(building, 0) if pvp() else Rush.seed_for(building)) << 8))      # (a crew: the host deals the seed)


## Before the first loop: another building. After a win: on to the next one.
func can_switch() -> bool:
	return drafting() and game.loop_no == 1 and game.recordings.is_empty() and (not pvp() or int(game.rush_match["round"]) == 0)


func step(d: int) -> void:
	game._play_ui("lever", -14.0, 1.6)
	start(posmod(Rush.building_of(game.level_seed) + d, Rush.BUILDINGS.size()))      # (-1 would mean "this one again")


static func money(n: int) -> String:
	var s := str(n)
	return "$" + (s if n < 1000 else s.substr(0, s.length() - 3) + "," + s.substr(s.length() - 3))


## A crew's row under the title: who has chosen what, and what each one's echoes bring in.
func _draw_crew(W: float) -> void:
	var n: int = game.players.size()
	for i in n:
		var p: String = game.players[i]
		var sum := 0
		for rec in game.recordings:
			if rec["player"] == p:
				sum += int(rec.get("earned", 0))
		var P: Dictionary = Rush.POWERS.get(String(game.rush_picks.get(p, "")), {})
		var cop: bool = p in game.rush_cops()
		var txt := "%s: %s" % [seat_label(p), "Guard" if cop else P["name"] if not P.is_empty() else "Choosing…"]
		if sum > 0:
			txt += "  +%s" % money(sum)      # (what their echoes bring in)
		var col: Color = RushPvpUi.COP if cop else P.get("col", Gfx.TEXT_DIM.lightened(0.2))
		var pitch := minf(290.0, (W - 60.0) / n)
		if Gfx.text_w(Gfx.bold(), txt, 14) + 30.0 > pitch:      # (six on a phone, or long names: smaller, then cut)
			txt = txt.replace("Choosing…", "…")
			while txt.length() > 6 and Gfx.text_w(Gfx.bold(), txt, 11) + 30.0 > pitch:
				var at := txt.find(":")
				if at < 4:
					break
				txt = txt.left(at - 1).trim_suffix("…").strip_edges().left(at - 2) + "…" + txt.substr(at)
			Gfx.pill(self, Vector2(W / 2 + (i - (n - 1) / 2.0) * pitch, 104), txt, 11, Color(col, 0.18), col, 10)
			continue
		Gfx.pill(self, Vector2(W / 2 + (i - (n - 1) / 2.0) * pitch, 104), txt, 14, Color(col, 0.18), col, 12)


func _draw() -> void:
	_again = Rect2()
	_redo = Rect2()
	_menu = Rect2()
	_prev = Rect2()
	_next = Rect2()
	_mode = Rect2()
	# the HUD's own canvas: laid out in its units, whatever the window
	var xf: Transform2D = game.hud.get_transform()
	draw_set_transform_matrix(xf)
	var W: float = game.hud.W
	var H: float = game.hud.H
	if not on():
		return      # (`visible` follows a frame late)
	match game.state_name():
		"BRIEFING":
			if drafting():
				_draw_draft(W, H)
		"PLAYING":
			if game.tablet_up:
				_draw_map(W, H)
			else:
				_draw_play(W, H)
		"WON", "OUT_OF_TURNS":
			if finale_on():
				_draw_finale(W, H)
			else:
				_draw_end(W, H, game.state_name() == "WON")


func _draw_draft(W: float, H: float) -> void:
	if _shown != game.loop_no * 100000 + game.recordings.size() + game.level_seed % 1000:
		_shown = game.loop_no * 100000 + game.recordings.size() + game.level_seed % 1000
		_opened = Gfx.now()
		sel = 0
	var t := Gfx.now() - _opened
	draw_rect(Rect2(0, 0, W, H), Color(Ui.INK_1, 1.0))
	var goal: int = game.level.def["target"]
	Ui.display_c(self, Vector2(W / 2, 40 if not (crew() and can_switch()) else 51), ("Who are you this time?" if not heist() else "A heist. Take your time") if not pvp() else "Round %d of %d" % [int(game.rush_match["round"]) + 1, RushPvp.rounds(game.rush_match["order"].size())], 34 if not (crew() and can_switch()) else 27, Gfx.TEXT)
	Gfx.text_c(self, Gfx.font(), Vector2(W / 2, 74 if not (crew() and can_switch()) else 78), ("Get %s into the van. No time limit, but the guards get tougher with everything you take and every time they see you." if not pvp() else ("Thieves get %s into the van. Guards must make %d catches." if not heist() else ("Thieves get %s into the van. Guards win once all %d thieves are in the cell together." if _thieves() > 1 else "The thief gets %s into the van. Guards win once they have caught them %d times.")) + (" Then the sides swap." if not RushPvp.final(game.rush_match) else " The last round!")) % (money(goal) if not pvp() else [money(goal), RushPvp.goal_for(game.players.size() - game.rush_cops().size(), game.rush_cops().size()) if not heist() else (_thieves() if _thieves() > 1 else Rush.tries(game.level))]), 16, Gfx.TEXT_DIM.lightened(0.3))
	if can_switch():      # which building: part of the plan
		var nm := "%s   %d / %d" % [game.level.def["name"], Rush.building_of(game.level_seed) + 1, Rush.BUILDINGS.size()]
		var nw := Gfx.text_w(Gfx.heading(), nm, 20)
		var ny := 104.0 if not crew() else 21.0
		if crew():
			nw = Gfx.text_w(Gfx.heading(), nm, 15)
		Gfx.text_c(self, Gfx.heading(), Vector2(W / 2, ny), nm, 20 if not crew() else 15, Gfx.GOLD)
		_prev = Rect2(W / 2 - nw / 2 - 60, ny - 22, 44, 44)
		_next = Rect2(W / 2 + nw / 2 + 16, ny - 22, 44, 44)
		if Touch.on:
			Ui.chevron(self, _prev.get_center(), -1.0, Gfx.GOLD)
			Ui.chevron(self, _next.get_center(), 1.0, Gfx.GOLD)
		else:      # (A / D choose the card: these say their own keys)
			Gfx.pill(self, _prev.get_center(), "W", 14, Color(Ui.INK_1, 0.9), Gfx.GOLD, 10)
			Gfx.pill(self, _next.get_center(), "S", 14, Color(Ui.INK_1, 0.9), Gfx.GOLD, 10)
	# the crew so far
	if crew():
		_draw_crew(W)
		if can_switch() and game.players.size() > 1:
			_mode = RushPvpUi.draw_mode(self, Vector2(W - 130, 30))
	if H > 520.0:      # (a phone on its side has no room for the plan)
		_draw_plan(Rect2(W / 2 - 440, 366, 880, H - 366 - 40))
	var o := offer()
	var cw := minf(290.0, (W - 120.0) / 3.0)
	var ch := 196.0
	_cards.clear()
	if guard():
		RushPvpUi.draw_card(self, W, t)
	for i in o.size() if not guard() else 0:
		var P: Dictionary = Rush.POWERS[o[i]]
		var k := Ui.ease_out_back(clampf((t - i * 0.07) / 0.3, 0.0, 1.0))
		var r := Rect2(W / 2 + (i - (o.size() - 1) / 2.0) * (cw + 24) - cw / 2, 140.0 + (1.0 - k) * 60 - (6 if i == sel else 0), cw, ch)
		_cards.append([o[i], r])
		var mine: bool = game.rush_picks.get(seat(), "") == o[i]
		if k <= 0.01:
			continue
		Ui.shadow(self, r, 18)
		Ui.rrect(self, r, Color(Ui.INK_1).lerp(P["col"], 0.16), 18, Color(P["col"], 1.0 if i == sel else 0.35), 3.0 if i == sel else 1.5)
		var c := Vector2(r.get_center().x, r.position.y + 58.0)
		draw_circle(c, 42, Color(P["col"], 0.22))
		_glyph(o[i], c, P["col"])
		Ui.display_c(self, Vector2(c.x, r.position.y + 120.0), P["name"], 26, Gfx.TEXT)
		var lines := _wrap((String(P["line"]) if not (pvp() and o[i] == "sneak") else "Computer guards don't see you while you carry nothing. Your loot leaves no clue.").replace("Press F", "Tap Throw" if Touch.on else "Press " + GameSettings.inst().hint("p1_throw")), 15, cw - 36)
		var y := r.position.y + (146.0 if lines.size() < 3 else 141.0)      # (three lines: clear of the number)
		for s in lines:
			Gfx.text_c(self, Gfx.font(), Vector2(c.x, y), s, 15 if lines.size() < 3 else 13, Gfx.TEXT_DIM.lightened(0.35))
			y += 21 if lines.size() < 3 else 15
		Gfx.pill(self, Vector2(c.x, r.end.y - 2), str(i + 1) if not mine else "Yours", 16, P["col"], Ui.INK_1, 14)
	Gfx.text_c(self, Gfx.font(), Vector2(W / 2, H - 20), ("Starting in %d…" % ceili(game.go_count_at - Gfx.now()) if game.go_count_at > Gfx.now() \
		else ("Waiting for the thieves to choose their powers." if not heist() else "Waiting for the thieves.") + ("   V: who guards." if can_switch() and not Touch.on else "") if guard() \
		else "Waiting for the others. You can still change your mind." if game.rush_picks.has(seat()) \
		else ("Tap a card. REWIND takes you back 4 seconds." if Touch.on else ("Press 1, 2 or 3, or click a card." if o.size() > 1 else "Press ENTER to start.") + ("   W / S: another building." if can_switch() else ""))), 15, Gfx.TEXT_DIM.lightened(0.2))
	if Touch.on:
		_menu = _button(Vector2(60, 30), "Menu")


## A plate big enough for a thumb; returns where it is.
func _button(c: Vector2, txt: String, col := Gfx.TEXT) -> Rect2:
	var w := Gfx.text_w(Gfx.bold(), txt, 16) + 36.0
	var r := Rect2(c.x - w / 2, c.y - 22, w, 44)
	Ui.rrect(self, r, Color(col, 0.14), 14, Color(col, 0.6), 1.5)
	Gfx.text_c(self, Gfx.bold(), c, txt, 16, col)
	return r


## Tab held, in the building: the plan, you, your side, and (a guard) the clues. Never where the
## other side is.
func _draw_map(W: float, H: float) -> void:
	var me: Actor = game.local_view().actor
	var lv: Level = game.level
	if me == null:
		return
	draw_rect(Rect2(0, 0, W, H), Color(0.03, 0.04, 0.07, 0.82))
	Ui.display_c(self, Vector2(W / 2, 40), lv.def["name"], 30, Gfx.TEXT)
	var s := minf((H - 150.0) / lv.h, (W - 120.0) / lv.w)
	var sz := Vector2(lv.w, lv.h) * s
	var o := Vector2(W / 2 - sz.x / 2, 74.0 + (H - 150.0 - sz.y) / 2.0)
	_draw_plan(Rect2(o, sz), false)
	var at := func(p: Vector2) -> Vector2: return o + p / Level.TILE * s
	if me.cop:
		for cl in lv.rush_clues:
			var k := 1.0 - float(lv.tick - int(cl["t"])) / RushPvp.CLUE
			var pts := PackedVector2Array()
			for p in cl["pts"]:
				pts.append(at.call(p))
			var col := Color(Gfx.GOLD if pts.size() == 1 else RushPvpUi.ICY, 0.35 + 0.65 * k)
			if pts.size() > 1:
				draw_polyline(pts, col, 2.5, true)
			draw_arc(pts[0], 9.0 + 3.0 * sin(Gfx.now() * 4.0), 0, TAU, 24, col, 2.5, true)
	for a in game.lives:
		if a.cop != me.cop:
			continue
		var c: Vector2 = at.call(a.position)
		var d: Vector2 = Vector2.from_angle(game.local_view().yaw) if a == me else a.facing.normalized()
		draw_colored_polygon(PackedVector2Array([c + d * 17.0, c + d.orthogonal() * 7.0, c - d.orthogonal() * 7.0]), a.color)
		draw_circle(c, 8.0, a.color)
		draw_arc(c, 9.0, 0, TAU, 24, Color.WHITE if a == me else Color(0, 0, 0, 0.6), 2.0, true)
		Gfx.text_c(self, Gfx.bold(), c - Vector2(0, 20), seat_label(a.player), 12, Gfx.TEXT)
	var note := "Your side and the clues. The thieves are not on it" if me.cop else ("You, your crew and the loot that is left" if crew() else "You and the loot that is left")
	Gfx.text_c(self, Gfx.font(), Vector2(W / 2, H - 46), note + ". You walk slowly while it is up.", 14, Gfx.TEXT_DIM.lightened(0.3))


## The building from above: what is where and worth what, and where each echo walks. So a loop
## can be planned (an echo on the vault's plate, a Bruiser through the cracked doors first).
func _draw_plan(box: Rect2, key := true) -> void:
	var lv: Level = game.level
	var s := minf(box.size.y / lv.h, (560.0 if key else box.size.x) / lv.w)
	var o := Vector2(box.position.x, box.position.y + (box.size.y - s * lv.h) / 2.0)
	var at := func(p: Vector2) -> Vector2: return o + p / Level.TILE * s
	Ui.rrect(self, Rect2(o, Vector2(lv.w, lv.h) * s).grow(6), Color(0.05, 0.07, 0.1, 1.0), 8, Color(1, 1, 1, 0.1), 1)
	for y in lv.h:
		for x in lv.w:
			var c := Vector2i(x, y)
			if lv.tile_at(c) == Level.FLOOR:
				draw_rect(Rect2(o + Vector2(c) * s, Vector2(s, s)).grow(0.3), Color(0.2, 0.24, 0.3) if not c in lv.exit_cells else Color(Gfx.GOOD, 0.75))
	for dr in lv.doors:
		var weak: bool = dr["chs"][0] in lv.def["weak"]
		var dc := Color(0.95, 0.5, 0.25) if weak else _ch(dr["chs"][0])
		if weak and lv.latched.has(dr["chs"][0]):      # (smashed: a hole with its frame)
			draw_rect(Rect2(o + Vector2(dr["cell"]) * s, Vector2(s, s)), Color(0.2, 0.24, 0.3))
			draw_rect(Rect2(o + Vector2(dr["cell"]) * s, Vector2(s, s)).grow(-1.5), Color(dc, 0.7), false, 1.5)
			continue
		draw_rect(Rect2(o + Vector2(dr["cell"]) * s, Vector2(s, s)).grow(-0.5), dc)
	for lk in lv.locks:
		draw_rect(Rect2(o + Vector2(lk["cell"]) * s, Vector2(s, s)).grow(-0.5), LOCKED if not lk["open"] else Color(0.2, 0.24, 0.3))
	for p in lv.plates:
		draw_circle(at.call(Level.center(p["cell"])), s * 0.5, _ch(p["ch"]))
		draw_arc(at.call(Level.center(p["cell"])), s * 0.75, 0, TAU, 20, _ch(p["ch"]), 1.5, true)
	for bn in lv.def.get("bins", []):      # (where you can hide)
		draw_circle(at.call(Level.center(Vector2i(bn[0], bn[1]))), s * 0.3, Color(0.5, 0.62, 0.56))
	if RushStatue.on(lv) and not lv.rush_statue["gone"]:
		var sp: Vector2 = at.call(lv.rush_statue["pos"] if not guard() else lv.rush_statue["start"])
		draw_circle(sp, s * 0.85, Color(Gfx.GOLD, 0.3))
		draw_circle(sp, s * 0.55, Gfx.GOLD)
		draw_arc(sp, s * 0.85, 0, TAU, 24, Gfx.GOLD, 1.5, true)
	var jc: Vector2 = at.call(Rush.cell_at(lv))
	draw_rect(Rect2(jc - Vector2(s, s) * 0.6, Vector2(s, s) * 1.2), Color(0.1, 0.12, 0.16))
	for i in 4:
		draw_line(jc + Vector2((i - 1.5) * s * 0.36, -s * 0.6), jc + Vector2((i - 1.5) * s * 0.36, s * 0.6), Color(0.8, 0.85, 0.95), 1.5)
	for g in lv.guards:      # the guards' rounds
		var gp: Array = g["pts"]
		for i in gp.size() - 1:
			draw_dashed_line(at.call(gp[i]), at.call(gp[i + 1]), Color(1.0, 0.35, 0.35, 0.8), 1.5, 5.0)
		draw_circle(at.call(gp[0]), 4.0, Color(1.0, 0.35, 0.35))
	var ended: bool = game.state_name() in ["WON", "OUT_OF_TURNS"]
	if not ended:
		_bodies_memo.clear()
	var bodies: Array = _bodies() if ended else game.recordings.map(func(rec): return [rec["path"], Rush.POWERS.get(String(rec.get("power", "")), {"col": Gfx.TEXT})["col"], [], true])
	var out := {}            # the loot already out (the finale)
	for b in bodies:
		var path: PackedVector2Array = b[0]
		var end: int = path.size() if _replay < 0 else mini(path.size(), _replay + 1)
		var pts := PackedVector2Array()
		var k := 1.0 if _replay < 0 else 0.5
		var mine: bool = b.size() > 4 and b[4]
		for i in range(0, end, 12):
			if i > 0 and path[i].distance_to(path[i - 12]) > 90.0:      # (a rewind or the cell: no line across the walls)
				if pts.size() > 1:
					_path(pts, b[1], k, mine)
				pts = PackedVector2Array()
			pts.append(at.call(path[i]))
		if _replay >= 0 and end > 0:
			pts.append(at.call(path[end - 1]))
		if pts.size() > 1:
			_path(pts, b[1], k, mine)
		if _replay >= 0 and end > 0:
			draw_circle(pts[-1], s * 0.34, b[1])
			if not b[3]:
				draw_arc(pts[-1], s * 0.5, 0, TAU, 24, Color.WHITE, 2.0, true)
		for d in b[2]:
			if _replay < 0 or int(d[0]) <= _replay:
				for id in d[1]:
					out[id] = true
	for it in lv.items:
		if not ended and not guard() and (it["gone"] or it["carrier"] != null):
			continue
		var p: Vector2 = at.call(it["pos"] if not ended and not guard() else it["start"])      # (a guard's plan: as it was)
		var mine: bool = not out.has(it["id"]) if ended else not game.recordings.any(func(rec): return it["id"] in rec.get("took", []))
		if _replay >= 0 and not mine:
			continue
		var a := 1.0 if mine else 0.25
		match String(it["kind"]):
			"gem": draw_colored_polygon(PackedVector2Array([p + Vector2(0, -4), p + Vector2(4, 0), p + Vector2(0, 4), p + Vector2(-4, 0)]), Color(0.55, 0.92, 1.0, a))
			"gold": draw_rect(Rect2(p - Vector2(5, 3), Vector2(10, 6)), Color(Gfx.GOLD, a))
			"loot": Ui.rrect(self, Rect2(p - Vector2(6, 6), Vector2(12, 12)), Color(0.88, 0.9, 0.95, a), 3)
	if not key:
		return
	# the key
	var x := o.x + lv.w * s + 28.0
	var y := box.position.y + 12.0
	var ways: Array = [[LOCKED, "Locked door: any key opens one"], ([_ch(1), "Vault door: %s drill opens it" % ("the thieves'" if guard() else "your")] if not RushStatue.on(lv) else [_ch(1), "Gate of the great hall: crank it up" if not guard() else "Gate: thieves crank it up"]), [Color(0.5, 0.62, 0.56), "Bin: thieves can hide in it" if guard() else "Bin: you can hide in it"]] if heist() \
		else [[Color(0.95, 0.5, 0.25), "Cracked door: a Bruiser or a bomb"], [_ch(lv.plates[0]["ch"]), "Vault door and its floor plate" if lv.def["opens"].values() == ["the vault"] else "Locked door and its floor plate"]]
	for row in [[Color(0.55, 0.92, 1.0), "Jewel  $150"], [Gfx.GOLD, "Gold bar  $400, one at a time" if not heist() or RushStatue.on(lv) else "Gold bar  $400, vault bag  $2,000"], [Color(0.88, 0.9, 0.95), "Safe  $1,000, hold E to open"]] + ways + [ [Gfx.GOOD, "Your van, where you start" if not guard() else "The thieves' van"], [Color(1.0, 0.35, 0.35), "Guards and their rounds"], [Color(0.42, 0.48, 0.6), "The cell, if you get caught" if not guard() else "The cell, for everyone you catch"]]:
		if row[1].begins_with("The cell"):      # (drawn as on the map: bars)
			for i in 4:
				draw_line(Vector2(x + 1.5 + i * 3.0, y - 6), Vector2(x + 1.5 + i * 3.0, y + 6), Color(0.8, 0.85, 0.95), 1.5)
		else:
			Ui.rrect(self, Rect2(x, y - 6, 12, 12), row[0], 3)
		draw_string(Gfx.font(), Vector2(x + 22, y + 5), row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.TEXT)
		y += 21.0 if not heist() else 18.5
	var hint := String(lv.def["about"]) + " A guard in your way? %s shoves them over." % GameSettings.inst().hint("p1_throw").capitalize()
	hint += " %s takes you back 4 seconds, without your loot." % ("REWIND" if Touch.on else back_key())
	if guard():
		hint = ("Locked doors stay shut for you too. Hold E at the drill to switch it off." if heist() and not RushStatue.on(lv) else "Locked doors stay shut for you too. The golden statue is half of what they need: don't let it out." if heist() else "Locked doors open for you, cracked ones don't.") + " You can't stand in front of the van, so look for thieves in the building. They can shove you over, and they get away with a rewind."
	for l in _wrap(hint, 13, box.end.x - x):
		draw_string(Gfx.font(), Vector2(x, y + 10), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT_DIM.lightened(0.3))
		y += 18.0


## The same colour a door and its plate have in the building.
func _ch(ch: int) -> Color:
	return game.heist._ch_color(ch)


func _wrap(s: String, fs: int, w: float) -> Array:
	var out: Array = [""]
	for word in s.split(" "):
		var t: String = (out[-1] + " " + word).strip_edges()
		if Gfx.text_w(Gfx.font(), t, fs) > w and out[-1] != "":
			out.append(word)
		else:
			out[-1] = t
	return out


func _glyph(p: String, c: Vector2, col: Color) -> void:
	match p:
		"thief":      # (a mask)
			var m := PackedVector2Array()
			for i in 33:
				var a := i * TAU / 32.0
				m.append(c + Vector2(cos(a) * 28.0, sin(a) * 13.0 + (4.0 if absf(cos(a)) < 0.35 and sin(a) < 0.0 else 0.0)))
			draw_colored_polygon(m.slice(0, 32), col)
			for sx in [-1.0, 1.0]:
				draw_circle(c + Vector2(sx * 12.0, 0), 6.0, Ui.INK_1)
				draw_circle(c + Vector2(sx * 12.0 + 1.5, -1.5), 2.2, Color.WHITE)
				draw_line(c + Vector2(sx * 27.0, 0), c + Vector2(sx * 36.0, 7.0), col, 4.0)
		"bruiser":
			Gfx.rrect(self, Rect2(c + Vector2(-22, -14), Vector2(44, 28)), col, 9)
			for i in 4:
				draw_circle(c + Vector2(-16 + i * 11, -14), 7, col.lightened(0.2))
		"sprinter":
			draw_colored_polygon(PackedVector2Array([c + Vector2(6, -28), c + Vector2(-18, 6), c + Vector2(-2, 6), c + Vector2(-8, 28), c + Vector2(18, -6), c + Vector2(2, -6)]), col)
		"cracker":
			draw_arc(c, 24, 0, TAU, 40, col, 6)
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8)
				draw_line(c + d * 14, c + d * 20, col, 3)
			draw_circle(c, 7, col)
		"sneak":
			draw_arc(c + Vector2(0, 14), 32, PI * 1.2, PI * 1.8, 20, col, 5)
			draw_arc(c + Vector2(0, -14), 32, PI * 0.2, PI * 0.8, 20, col, 5)
			draw_line(c + Vector2(-24, 24), c + Vector2(24, -24), col, 5)
		"magnet":
			draw_arc(c + Vector2(0, 2), 18, 0, PI, 24, col, 11)
			for x in [-18, 18]:
				draw_line(c + Vector2(x, 2), c + Vector2(x, -14), col, 11)
				draw_line(c + Vector2(x, -14), c + Vector2(x, -24), Color.WHITE, 11)
		"bomber":
			draw_circle(c + Vector2(-3, 6), 20, col)
			draw_line(c + Vector2(9, -8), c + Vector2(20, -20), col, 5)
			Ui.sparkle(self, c + Vector2(23, -23), 9, Color(1, 0.95, 0.6))


var _mine := 0
static var _throw_told := 0.0
var _out_at := -10.0       # when you last got out of the cell
static var _ring_told := 0.0      # s the noise ring has been explained this session
var _mine_at := -10.0      # when you last put something in the van yourself


func _draw_play(W: float, H: float) -> void:
	var lv: Level = game.level
	var goal: int = lv.def["target"]
	if lv.haul != _haul:
		if lv.haul > _haul:
			_haul_at = Gfx.now()
		_haul = lv.haul
	var mine := int(lv.rush_by.get(game.local_view().actor.tag, 0)) if game.local_view().actor != null else 0
	if mine != _mine:
		_mine_at = Gfx.now() if mine > _mine else -10.0
		_mine = mine
	var b := Ui.bump(Gfx.now() - _haul_at)
	var top := 14.0
	var bw := 300.0 if not Touch.on else 200.0
	var mid := top_mid(W)
	var r := Rect2(mid - bw / 2, top, bw, 32)
	Ui.rrect(self, r, Color(Ui.INK_1, 0.86), 20, Color(Gfx.GOLD, 0.4 + 0.6 * b), 1.5)
	var k := clampf(float(lv.haul) / goal, 0.0, 1.0)
	if k > 0.03:
		Ui.rrect(self, Rect2(r.position + Vector2(4, 4), Vector2((r.size.x - 8) * k, 24)), Color(Gfx.GOLD, 0.4 + 0.4 * b), 12)
	Gfx.text_c(self, Gfx.bold(), r.get_center(), "%s / %s" % [money(lv.haul), money(goal)], int(18 + 4 * b), Gfx.TEXT)
	var me: Actor = game.local_view().actor
	if me == null:
		return
	if me.cop:
		_draw_alarm(W)
		RushPvpUi.draw_guard(self, W, H, me)
		_draw_give(W, H)
		return
	# one row under it: the power, then the pockets (they used to hang over the hands and the prompt)
	var P: Dictionary = Rush.POWERS.get(me.power, {})
	var mx := Rush.pocket_max(me)
	var full := me.pocket.size() >= mx
	var name := ("Pockets full: run to the van!" if full else String(P.get("name", "")) + (": next bomb in %d s" % ceili(me.bomb_cd / 60.0) if me.bombed else ""))
	if me.power == "sneak" and not full:      # (does it work right now?)
		name = "Sneak: seen while you carry" if Rush.loaded(me) else "Sneak: unseen" if not pvp() else "Sneak: computer guards can't see you"
	elif me.power == "thief" and not full:
		name = RushHeist.note(lv)
		if name == "":
			name = "Just a thief" if not heist() else "Find loot, drill the vault" if not RushHeist.vault_open(lv) else "Carry the bags to the van" if lv.items.any(func(it): return not it["gone"] and Rush.worth(it) == RushHeist.BAG) else "Fill the van"
	elif me.power == "bruiser" and not full and me.shove_cd > 0:
		name = "Bruiser: catching breath, %d s" % ceili(me.shove_cd / 60.0)
	var fg: Color = Gfx.GOLD if full else P.get("col", Gfx.TEXT)
	var nw := Gfx.text_w(Gfx.bold(), name, 13)
	var rw := nw + 18.0 + mx * 20.0 + 24.0
	var rr := Rect2(mid - rw / 2, top + 38.0, rw, 24)
	Ui.rrect(self, rr, Color(Ui.INK_1, 0.8), 12, Color(fg, 0.5), 1.25)
	draw_string(Gfx.bold(), Vector2(rr.position.x + 12, rr.position.y + 16.5), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, fg)
	for i in mx:
		var c := Vector2(rr.position.x + 12 + nw + 18 + i * 20 + 8, rr.get_center().y)
		var pts := PackedVector2Array([c + Vector2(-7, -2), c + Vector2(-4, -7), c + Vector2(4, -7), c + Vector2(7, -2), c + Vector2(0, 7)])
		if i < me.pocket.size():
			draw_colored_polygon(pts, Color(0.5, 0.9, 1.0))
		pts.append(pts[0])
		draw_polyline(pts, Color(1, 1, 1, 0.5), 1.25, true)
	# who is who: each echo's power over its head, guards on the floor
	var v = game.local_view()
	var note := ""
	for p in lv.plates:
		var left: int = int(lv.rush_open.get(p["ch"], 0)) - lv.tick
		if left > 0:
			var nm := String(lv.def["opens"][p["ch"]])
			note = "%s is open: %d s" % [nm.left(1).to_upper() + nm.substr(1), ceili(left / 60.0)]
	if RushHeist.on(lv) and me.held != null:
		if RushStatue.on(lv) and RushStatue.open(lv) and not lv.rush_statue["gone"] and me.position.distance_to(lv.rush_statue["pos"]) < RushStatue.GRIP:
			note = "Hands full: put that down to carry the statue"
		elif not RushHeist.vault_open(lv) and RushHeist.at_drill(lv, me) and not lv.rush_drill["on"]:
			note = "Hands full: put that down to use the drill"
		elif Rush.worth(me.held) > 0 and _throw_told < 6.0:      # (the best trick, and nobody found it)
			_throw_told += get_process_delta_time()
			note = "Throw it at a guard to knock them out"
	if lv.rush_dark > 0:
		note = "Lights out for %d s: guards see less than half as far" % ceili(lv.rush_dark / 60.0)
	if _in_cell and not me.jailed:
		_out_at = Gfx.now()
	if me.safe > 0 and Gfx.now() - _out_at < 6.0:      # (you are suddenly somewhere else: say where)
		note = "You're out%s! No guard can catch you for %d s" % [", back at the van" if not pvp() else " through a vent", ceili(me.safe / 60.0)]
	elif me.safe > 0:
		note = "No guard can catch you for %d s: run!" % ceili(me.safe / 60.0)
	elif Gfx.now() - _mine_at < 4.0 and Rush.near_van(lv, me.position) and me.pocket.is_empty() and Rush.can_rewind(me) \
			and me.hist[0].distance_to(me.position) > 96.0 and not lv.guards.any(func(g): return int(g["sleep_t"]) == 0 \
			and (g["pos"] as Vector2).distance_to(me.hist[0]) < 6.0 * Level.TILE):      # (never an invitation into a guard's arms)
		note = "Loot is in the van! %s takes you back to where you were 4 seconds ago" % ("REWIND" if Touch.on else back_key())
	elif note == "" and me.held == null and lv.guards.any(func(g): return int(g["sleep_t"]) > 0 and int(g["sleep_t"]) < 3600 and Rush._ahead(lv, me, g["pos"])):
		note = "Out cold. Shoving does nothing until they wake up"
	elif note == "" and heist() and me.bin < 0 and me.held == null and _bin_told < 6.0 and (lv.def.get("bins", []) as Array).any(func(c): return Level.center(Vector2i(c[0], c[1])).distance_to(me.position) < 3.5 * Level.TILE and lv._reach(me.position, Level.center(Vector2i(c[0], c[1])))):
		_bin_told += get_process_delta_time()
		note = "You can hide in that bin. Guards walk past"
	elif note == "" and me.sprinting and me.walking and _ring_told < 5.0:      # (what the ring on the floor is)
		_ring_told += get_process_delta_time()
		note = "The ring is your noise: guards inside it hear you run"
	elif note == "" and me.shove_cd > 0 and me.held == null and lv.guards.any(func(g): return int(g["sleep_t"]) == 0 and Rush._ahead(lv, me, g["pos"])):
		note = "You need %d s before you can shove again" % ceili(me.shove_cd / 60.0)
	elif note == "" and me.held != null and lv.items.any(func(it): return it != me.held and not it["gone"] and it["carrier"] == null and it["kind"] in ["gold", "loot", "key"] and not it["locked"] and me.position.distance_to(it["pos"]) < 40.0):
		note = "Hands full: %s puts down what you carry" % ("USE" if Touch.on else GameSettings.inst().hint("p1_use"))
	_lesson_step(me)
	var teach := lesson >= 0 and me.safe == 0
	if teach:
		note = lesson_text()
	if note != "" and not me.jailed:
		Gfx.pill(self, Vector2(W / 2, top + 112.0), note, 13 if not teach or Ui.compact else 16, Color(Ui.INK_1, 0.8 if not teach else 0.92), Color(0.55, 0.75, 1.0) if not teach else Gfx.GOLD, 10)
	_draw_alarm(W)
	_draw_back(W, H, me)
	_draw_give(W, H)
	if pvp() and not me.jailed and RushPvpUi.draw_thief(self, W, H, me):
		return
	if me.bin >= 0:      # out through the gap under the lid (draw_slit)
		Gfx.pill(self, Vector2(W / 2, H * 0.66), "They saw you climb in!" if me.bin_seen else "Nobody sees you in here. Your tail sticks out a bit" if pvp() else "The guards don't see you in here", 15, Color(Ui.INK_1, 0.9), Gfx.DANGER.lightened(0.25) if me.bin_seen else Gfx.GOOD, 11)
		_prompt(W, H * (1.24 if not Touch.on else 1.36), "USE" if Touch.on else GameSettings.inst().hint("p1_use"), "Climb out")
		return
	if me.jailed:
		_draw_cell(W, H, me)
		return
	_in_cell = false
	if me.grab_t > 0:      # the last moment to do something
		var gk := float(me.grab_t) / Rush.GRAB
		draw_rect(Rect2(0, 0, W, H), Color(0.5, 0.05, 0.05, 0.3))
		var gy := H * 0.34 if not Touch.on else H * 0.4
		var gw := 260.0 if not Touch.on else 150.0
		var gd := 42.0 if not Touch.on else 30.0
		Ui.display_c(self, Vector2(W / 2, gy), "Grabbed!", 58 if not Touch.on else 42, Gfx.TEXT)
		Ui.rrect(self, Rect2(W / 2 - gw / 2, gy + gd, gw, 8), Color(0, 0, 0, 0.5), 4)
		Ui.rrect(self, Rect2(W / 2 - gw / 2, gy + gd, gw * gk, 8), Gfx.DANGER.lightened(0.15), 4)
		if Rush.can_rewind(me):
			_prompt(W, H, back_key() if not Touch.on else "REWIND", "Slip away!", gk)
		else:
			Gfx.text_c(self, Gfx.font(), Vector2(W / 2, gy + gd + 30), "Your rewind isn't ready" + (". A friend can shove them off" if crew() else ""), 18, Gfx.TEXT)
		return
	var dp := RushHeist.prompt(lv, me)      # (a heist: the vault's drill)
	if not dp.is_empty() and me.grab_t == 0:
		_prompt(W, H, "USE" if Touch.on else GameSettings.inst().hint("p1_use"), dp[0], maxf(0.001, dp[1]))
	# what the nearest loot is worth
	var near: Array = lv.items.filter(func(it): return not it["gone"] and it["carrier"] == null and Rush.worth(it) > 0 \
		and me.position.distance_to(it["pos"]) < 300.0 and lv._reach(me.position, it["pos"]))
	near.sort_custom(func(p, q): return me.position.distance_squared_to(p["pos"]) < me.position.distance_squared_to(q["pos"]))
	var used: Array = [Rect2(W / 2 - 160, 0, 320, top + 126.0), Rect2(W / 2 - 60, H - 110, 120, 110), Rect2(W - 270, 0, 270, 96), _alarm_rect(W).grow_individual(6, 10, 6, 36), Rect2(W / 2 - 150, H / 2 - 40, 300, 150)]
	if game.hud.marker_rect.has_area():
		used.append(game.hud.marker_rect)
	if DesignHud.tips_end > 0.0:
		used.append(Rect2(W / 2 - 350, 0, 700, DesignHud.tips_end + 4.0))
	for g in lv.guards:      # (a guard's "!" is worth more than a price)
		var gp: Vector3 = v.to_screen(Heist3D.p3(g["pos"], 2.3))
		if gp.z > 0.0 and Level.watch_stage(g) > 0:
			used.append(Rect2(gp.x - 26, gp.y - 34, 52, 56))
	for it in near.slice(0, 5):
		var ip: Vector3 = v.to_screen(Heist3D.p3(it["pos"], 1.1))
		if ip.z <= 0.0:
			continue
		var txt := money(Rush.worth(it))
		var tw := Gfx.text_w(Gfx.bold(), txt, 12) + 16.0
		var tr := Rect2(ip.x - tw / 2, ip.y - 10, tw, 20)
		if used.any(func(q): return (q as Rect2).intersects(tr)):
			continue
		used.append(tr)
		Gfx.pill(self, Vector2(ip.x, ip.y), txt, 12, Color(Ui.INK_1, 0.7), Gfx.GOLD, 8)
	# a guard within reach of a shove
	if me.down == 0 and (me.held == null or me.held["kind"] == "key") and me.shove_cd == 0 and not (me.power == "bomber" and not me.bombed):
		for g in lv.guards:
			var gs: Vector2 = g["pos"] - me.position
			if int(g["sleep_t"]) == 0 and gs.length() < Rush.SHOVE and gs.normalized().dot(me.facing) > 0.5 \
					and lv._reach(me.position, g["pos"]) and v.to_screen(Heist3D.p3(g["pos"], 1.0)).z > 0.0:
				var sk := Ui.key_hint_w(GameSettings.inst().hint("p1_throw"), "Shove the guard!", 16)
				Ui.rrect(self, Rect2(W / 2 - sk / 2 - 12, H / 2 - 62, sk + 24, 32), Color(Ui.INK_1, 0.88), 14, Color(Gfx.GOLD, 0.8), 1.5)
				Ui.key_hint(self, Vector2(W / 2 - sk / 2, H / 2 - 46), GameSettings.inst().hint("p1_throw"), "Shove the guard!", 16)
				break
	elif me.down == 0 and me.held != null and Rush.worth(me.held) > 0:      # (loot flies further than your arms reach)
		var tp: Array = lv.throw_path(me)["pts"]
		for g in lv.guards:
			if int(g["sleep_t"]) == 0 and lv._clear_line(me.position, g["pos"]) and tp.any(func(p): return (p as Vector2).distance_to(g["pos"]) < 20.0):
				_prompt(W, H, GameSettings.inst().hint("p1_throw") if not Touch.on else "THROW", "Throw it at the guard!")
				break
	if me.down == 0 and (me.held == null or me.held["kind"] == "key") and me.shove_cd == 0 and not (me.power == "bomber" and not me.bombed):
		for o in game.lives:      # (a guard player too)
			var os: Vector2 = o.position - me.position
			if o.cop and o.down == 0 and o.safe == 0 and me.safe == 0 and os.length() < Rush.SHOVE and os.normalized().dot(me.facing) > 0.5 and lv._reach(me.position, o.position):
				_prompt(W, H, GameSettings.inst().hint("p1_throw"), "Shove the guard!")
				break
	# a guard after you whom you can't see: which way he comes from
	if me.down == 0:
		for g in lv.guards:
			var gt: Vector2 = g["pos"] - me.position
			var rel := wrapf(gt.angle() - v.yaw, -PI, PI)
			if Engine.get_process_frames() - RushPvpUi.warned > 2 and (g.get("watching") == me or int(g["hunt"]) == lv._actors.find(me) and int(g["hunt"]) >= 0) and int(g["sleep_t"]) == 0 and gt.length() < 320.0 and absf(rel) > deg_to_rad(48.0):
				var side := 1.0 if rel > 0.0 else -1.0
				var behind := absf(rel) > deg_to_rad(130.0)
				var pc := Vector2(W / 2 + side * minf(W * 0.34, 400.0), H * 0.58)      # (under the van's arrow)
				var pulse := 0.75 + 0.25 * sin(Gfx.now() * 12.0) * (0.0 if Gfx.calm_fx else 1.0)
				Ui.arrow_head(self, pc + Vector2(side * 74.0, 0), 0.0 if side > 0.0 else PI, 14.0, Color(Gfx.DANGER.lightened(0.15), pulse))
				Gfx.pill(self, pc, "Guard behind you!" if behind else "Guard!", 15, Color(Ui.INK_1, 0.85), Gfx.DANGER.lightened(0.2), 10)
				break
	for g in lv.guards:      # (out cold, but not for long)
		var nap := int(g["sleep_t"])
		if nap > 0 and nap < 150 and me.position.distance_to(g["pos"]) < 220.0 and lv._clear_line(me.position, g["pos"]):
			var wp: Vector3 = v.to_screen(Heist3D.p3(g["pos"], 1.5))
			if wp.z > 0.0:
				Gfx.pill(self, Vector2(wp.x, wp.y), "Waking up!", 13, Color(Ui.INK_1, 0.85), Gfx.DANGER.lightened(0.25), 9)
	_draw_dropped(W, H, me, v)
	# a friend in the cell: who, and how to get them out
	for a in game.lives:
		if a.jailed and a != me:
			var cp: Vector3 = v.to_screen(Heist3D.p3(a.position, 2.75))
			var near_cell: bool = me.position.distance_to(a.position) < 1.8 * Level.TILE
			if near_cell:
				_prompt(W, H, GameSettings.inst().hint("p1_use"), "Free %s (hold)" % seat_label(a.player), float(a.jail_t) / Rush.cell_self(game.level))
			elif cp.z > 0.0:
				Gfx.pill(self, Vector2(clampf(cp.x, 110.0, W - 110.0), maxf(cp.y, 152.0)), "%s: in the cell" % seat_label(a.player), 13, Color(Ui.INK_1, 0.8), Gfx.PLAYER[a.player], 9)
			break


func _draw_give(W: float, H: float) -> void:
	if Gfx.now() - give_at < 3.0:
		Gfx.pill(self, Vector2(W / 2, H * 0.3), "Press %s again to give up the round" % GameSettings.inst().hint("p1_done"), 16, Color(Ui.INK_1, 0.92), Gfx.DANGER.lightened(0.2), 12)


func back_key() -> String:
	return "LB" if GameSettings.inst().using_pad else "R"


func _prompt(W: float, H: float, key: String, txt: String, k := 0.0) -> void:
	var w := Ui.key_hint_w(key, txt, 16)
	var r := Rect2(W / 2 - w / 2 - 12, H / 2 + (56 if not Touch.on else 18), w + 24,      # (a phone: above the rewind button)
		 38 if k > 0.0 else 32)
	Ui.rrect(self, r, Color(Ui.INK_1, 0.88), 14, Color(Gfx.GOOD, 0.8), 1.5)
	if k > 0.0:
		Ui.rrect(self, Rect2(r.position + Vector2(12, r.size.y - 8), Vector2((r.size.x - 24) * clampf(k, 0.0, 1.0), 3)), Gfx.GOOD, 2)
	Ui.key_hint(self, Vector2(W / 2 - w / 2, Ui.hint_baseline(r.position.y + 16, 16)), key, txt, 16)


func _alarm_rect(W: float) -> Rect2:
	var right := W - 20.0
	var tz: Dictionary = game.hud.touch_zones()
	if not tz.is_empty():
		right = (tz["top"] as Rect2).end.x
	return Rect2(right - 232, 10, 232, 50)


## Where the money bar and the row under it sit: the middle, on a phone left of the alarm.
func top_mid(W: float) -> float:
	return W / 2 if not Touch.on else minf(W / 2, _alarm_rect(W).position.x - 12.0 - 100.0)


## Top right: how alarmed the building is (1-5) and how long you have been in.
func _draw_alarm(W: float) -> void:
	var lvl := Rush.level_of(game.level)
	if lvl != _lvl:
		if lvl > _lvl:
			_lvl_at = Gfx.now()
		_lvl = lvl
	var col: Color = [Gfx.GOOD, Gfx.GOLD, Gfx.GOLD, Color(1.0, 0.55, 0.25), Gfx.DANGER][lvl - 1]
	var b := Ui.bump(Gfx.now() - _lvl_at, 0.6)
	var r := _alarm_rect(W)
	Ui.rrect(self, r, Color(Ui.INK_1, 0.86), 14, Color(col, 0.35 + 0.6 * b), 1.5)
	Ui.eyebrow(self, Vector2(r.position.x + 16, 28), "ALARM", Gfx.TEXT_DIM.lightened(0.2), 11)
	for i in 5:
		Ui.rrect(self, Rect2(r.position.x + 16 + i * 25, 38, 20, 10), col if i < lvl else Color(1, 1, 1, 0.1), 4)
	Ui.eyebrow(self, Vector2(r.position.x + 162, 28), "TIME", Gfx.TEXT_DIM.lightened(0.2), 11)
	Ui.display(self, Vector2(r.position.x + 162, 51), game.fmt_time(game.tick), 22, Gfx.TEXT)
	var count := ""
	if pvp() and not guard():      # how close the guards are to winning
		var n := RushPvp.catches(game.lives)
		var need := RushPvp.goal(game.lives)
		if heist():
			n = game.lives.filter(func(a): return not a.cop and a.jailed).size()
			need = game.lives.filter(func(a): return not a.cop).size()
			if need == 1:
				n = RushPvp.catches(game.lives)
				need = Rush.tries(game.level)
		count = ("%d of %d caught" if not heist() or _thieves() == 1 else "%d of %d in the cell") % [n, need]
		if Gfx.now() - _lvl_at >= 2.5:
			Gfx.pill(self, Vector2(r.get_center().x, 78), count, 13, Color(Ui.INK_1, 0.85), Gfx.DANGER.lightened(0.25) if n * 2 >= need else Gfx.TEXT_DIM.lightened(0.3), 9)
	elif not pvp() and not crew():      # (alone: how often you may still be caught)
		var me: Actor = game.lives[0]
		count = "Caught %d of %d" % [me.caught, Rush.tries(game.level)]
		if Gfx.now() - _lvl_at >= 2.5:
			Gfx.pill(self, Vector2(r.get_center().x, 78), count, 13, Color(Ui.INK_1, 0.85), Gfx.DANGER.lightened(0.25) if me.caught >= Rush.tries(game.level) - 1 else Gfx.TEXT_DIM.lightened(0.3), 9)
	if Gfx.now() - _lvl_at < 2.5:
		var woke: bool = game.level.guards.any(func(g): return int(g["wake"]) == lvl)
		Gfx.pill(self, Vector2(r.get_center().x, 78), ("A guard woke up!" if woke else "You get faster" if guard() else "Guards get faster") + ("   " + count if count != "" else ""), 13, Color(Ui.INK_1, 0.85), col, 9)


## Bottom centre: the rewind, ready or filling up.
func _draw_back(W: float, H: float, me: Actor) -> void:
	var ready := Rush.can_rewind(me)
	var k := 1.0 - float(me.back_cd) / Rush.BACK_CD
	var hints: Rect2 = game.hud._controls_bar(Rect2(0, 0, W, H))
	var c := Vector2(W / 2, H - 64.0 if hints.size.x <= 0.0 else hints.position.y - 46.0)
	var col: Color = Color(0.45, 0.85, 1.0) if ready else Gfx.TEXT_DIM
	if ready and not _was_ready:
		_ready_at = Gfx.now()
		game._play_ui("choice_tick", -6.0, 1.5)
	_was_ready = ready
	var rad := 27.0 + 6.0 * Ui.bump(Gfx.now() - _ready_at, 0.4)
	if Touch.on:      # (a thumb's button, by the other ones)
		c = Vector2(W - 290.0, H - 60.0)
		rad += 7.0
	_back_btn = Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2)
	draw_circle(c, rad, Color(Ui.INK_1, 0.86))
	draw_arc(c, rad - 3.0, -PI / 2, -PI / 2 + TAU * k, 48, col, 4.0, true)
	# a clock hand arrow running backwards
	draw_arc(c, rad * 0.42, -PI * 0.35, PI * 1.2, 24, col, 3.0, true)
	Ui.arrow_head(self, c + Vector2.from_angle(-PI * 0.35) * rad * 0.42, -PI * 0.85, 8.0, col)
	var txt := "No rewind in the cell" if me.jailed else "Not while frozen" if me.ice > 0 else ("Rewind: you drop your loot" if Rush.loaded(me) and not Touch.on else "Rewind") if ready else ("%d s" % ceili(me.back_cd / 60.0) if me.back_cd > 0 else "Rewind")
	if Touch.on:
		Gfx.pill(self, c + Vector2(0, rad - 2), txt, 12, Color(Ui.INK_1, 0.9), col, 8)
	else:
		Gfx.pill(self, c + Vector2(0, rad + 6), "%s  %s" % [back_key(), txt], 12, Color(Ui.INK_1, 0.9), col, 8)
	if not Touch.on and not me.cop and not me.jailed and me.bin < 0 and me.grab_t == 0 and me.ice == 0:      # your arms: a shove (or what you hold) ready, or catching breath
		var loaded: bool = me.held != null and me.held["kind"] != "key"
		var bomb: bool = me.held == null and me.power == "bomber" and not me.bombed
		var wait: float = 0.0 if loaded or bomb else clampf(float(me.shove_cd) / maxf(Rush.shove_wait(game.level), me.shove_cd), 0.0, 1.0)
		var fc: Color = Gfx.GOLD if wait <= 0.0 else Gfx.TEXT_DIM
		var q := c - Vector2(Gfx.text_w(Gfx.bold(), "%s  %s" % [back_key(), txt], 12) / 2.0 + 64.0, -5.0)
		draw_circle(q, 21.0, Color(Ui.INK_1, 0.86))
		draw_arc(q, 18.5, -PI / 2, -PI / 2 + TAU * (1.0 - wait), 40, fc, 3.5, true)
		for s in [-1.0, 1.0]:      # two paws pushing
			draw_circle(q + Vector2(s * 6.0, 1.0), 4.5, fc)
			draw_line(q + Vector2(s * 6.0, 1.0), q + Vector2(s * 6.0, 9.0), fc, 3.5, true)
		Gfx.pill(self, c + Vector2(q.x - c.x, rad + 6), "%s  %s" % [GameSettings.inst().hint("p1_throw"), "Throw" if loaded else "Bomb" if bomb else "Shove" if wait <= 0.0 else "%d s" % ceili(me.shove_cd / 60.0)], 12, Color(Ui.INK_1, 0.9), fc, 8)
	var since := Gfx.now() - _back_at
	if since < 0.5 and not Gfx.calm_fx:      # the jump itself: a cool flash closing in
		var q := 1.0 - since / 0.5
		for i in 4:
			draw_arc(Vector2(W / 2, H / 2), lerpf(60.0, W * 0.62, q) + i * 26.0, 0, TAU, 64, Color(0.5, 0.88, 1.0, 0.5 * q), 10.0 * q, true)
		draw_rect(Rect2(0, 0, W, H), Color(0.4, 0.8, 1.0, 0.22 * q))


## In the cell.
func _draw_cell(W: float, H: float, me: Actor) -> void:
	if not _in_cell:
		_caught_at = Gfx.now()
	_in_cell = true
	var since := Gfx.now() - _caught_at
	var k := 1.0 - smoothstep(1.6, 2.2, since)      # the news, then out of the way
	draw_rect(Rect2(0, 0, W, H), Color(0.05, 0.07, 0.14, 0.12 + 0.28 * k))
	var cy := H * 0.36 if not Touch.on else H * 0.4
	var cd := 42.0 if not Touch.on else 32.0
	if k > 0.0:
		Ui.display_c(self, Vector2(W / 2, cy), "Caught!", 54 if not Touch.on else 42, Color(Gfx.TEXT, k))
	var key := "USE" if Touch.on else GameSettings.inst().hint("p1_use")
	var txt := "Pick the lock and crawl out at the van" if not pvp() else "Pick the lock and crawl out far from the guards"
	if lone():
		var left: int = Rush.tries(game.level) - me.caught
		txt = "%s, and the round is over" % ("Caught once more" if left == 1 else "Caught %d more times" % left)
	elif pvp() and not heist():
		var left: int = RushPvp.goal(game.lives) - RushPvp.catches(game.lives)
		txt = "One more catch and the guards win" if left == 1 else "%d more catches and the guards win" % left
	elif game.lives.filter(func(a): return not a.jailed).size() <= 1:
		txt = "If everybody is in here at once, the round is over"
	Gfx.pill(self, Vector2(W / 2, cy + cd), txt, 16 if not Touch.on else 13, Color(Ui.INK_1, 0.8), Gfx.TEXT, 10)
	var helped: bool = not me.use_held and me.jail_t > _cell_was
	_cell_was = me.jail_t
	_prompt(W, H, key, "A friend is helping: hold on!" if helped else "Slowly: a guard is watching you" if Rush.watched(game.level) else "Pick the lock (hold)", maxf(0.001, float(me.jail_t) / Rush.cell_self(game.level)))


var _in_cell := false
var _caught_at := -10.0
var _cell_was := 0


## Everyone in the loop just played: [path, colour, deliveries [[tick, ids], ...], is an echo].
func _bodies() -> Array:
	if not _bodies_memo.is_empty():
		return _bodies_memo
	for rec in game.recordings:
		_bodies_memo.append([rec["path"], Rush.POWERS.get(String(rec.get("power", "")), {"col": Gfx.TEXT})["col"], rec["banked"], true])
	for i in game.lives.size():
		if i < game.cur.size():
			_bodies_memo.append([game.cur[i]["path"], Rush.POWERS.get(game.lives[i].power, {"col": Gfx.TEXT})["col"] if not crew() else Gfx.PLAYER[game.lives[i].player], game.lives[i].banked, false, game.lives[i] == game.local_view().actor])
	_bodies_memo.sort_custom(func(x, y): return int(x.size() > 4 and x[4]) < int(y.size() > 4 and y[4]))      # (yours on top)
	return _bodies_memo


## One stretch of somebody's way on the plan: yours is a clear line, the others' stay behind it.
func _path(pts: PackedVector2Array, col: Color, k: float, mine: bool) -> void:
	if not crew():
		draw_polyline(pts, Color(col, 0.75 * k), 1.75, true)
	elif mine:
		draw_polyline(pts, Color(0.03, 0.04, 0.06, 0.8 * k), 5.0, true)
		draw_polyline(pts, Color(col.lightened(0.15), k), 2.5, true)
	else:
		draw_polyline(pts, Color(col, 0.28 * k), 1.25, true)


func finale_on() -> bool:
	return on() and game.state_name() == "WON" and Gfx.now() - finale_at < FINALE


## The whole robbery once more in a few seconds: every one of you at once, the money adding up.
func _draw_finale(W: float, H: float) -> void:
	var lv: Level = game.level
	var age := Gfx.now() - finale_at
	if age < CHEER:      # (it used to cut from running to a black page with a plan on it)
		draw_rect(Rect2(0, 0, W, H), Color(Ui.INK_1, lerpf(0.45 * smoothstep(0.0, 0.25, age), 1.0, smoothstep(CHEER - 0.4, CHEER, age))))
		var a := 1.0 - smoothstep(CHEER - 0.35, CHEER - 0.05, age)
		var pop := 0.0 if Gfx.calm_fx else 16.0 * (1.0 - smoothstep(0.0, 0.3, age))
		Ui.display_c(self, Vector2(W / 2, H * 0.44), "You made it!" if not pvp() else "Thieves win!", int((64 if not Touch.on else 46) + pop), Color(Gfx.GOLD, a))
		Gfx.text_c(self, Gfx.bold(), Vector2(W / 2, H * 0.44 + 44), "%s in the van" % money(lv.haul), 20 if not Touch.on else 16, Color(Gfx.TEXT, a))
		return
	var k := clampf((age - CHEER - 0.3) / (FINALE - CHEER - 1.6), 0.0, 1.0)
	_replay = int(k * lv.tick)
	draw_rect(Rect2(0, 0, W, H), Color(Ui.INK_1, 1.0))
	var sum := 0
	var fresh := 0.0
	for b in _bodies():
		for d in b[2]:
			if int(d[0]) <= _replay:
				for id in d[1]:
					sum += Rush.worth(lv.items[id])
				fresh = maxf(fresh, 1.0 - (_replay - int(d[0])) / 60.0)
	if k >= 1.0:
		sum = lv.haul
	if sum > _last_sum and _last_sum >= 0:
		game._play_ui("coin", -8.0, 1.0 + 0.5 * k)
	_last_sum = sum
	Gfx.text_c(self, Gfx.font(), Vector2(W / 2, 30), "The whole robbery once more" if _bodies().size() == 1 else "All %d of you, the whole robbery" % _bodies().size(), 18, Gfx.TEXT_DIM.lightened(0.3))
	Ui.display_c(self, Vector2(W / 2, 74), money(sum), int(48 + 8 * fresh * (0.0 if Gfx.calm_fx else 1.0)), Gfx.GOLD)
	var bw := minf(W - 120.0, (H - 180.0) * 2.0)
	_draw_plan(Rect2(W / 2 - bw / 2, 112, bw, bw / 2), false)
	Gfx.text_c(self, Gfx.font(), Vector2(W / 2, H - 26), "Tap to skip" if Touch.on else "Any key: skip", 14, Gfx.TEXT_DIM)
	_replay = -1


## You and the others beside the headline, cheering or behind bars.
func _draw_podium(r: Rect2, won: bool) -> void:
	var key := "%d|%d|%s|%s" % [game.level_seed, game.loop_no, won, r.size]
	if _podium == null:
		_podium = preload("res://scripts/rush_podium.gd").new()
		add_child(_podium)
	if _podium.key != key:
		var who_all: Array = [seat()] + game.players.filter(func(p): return p != seat())
		var list: Array = []
		for p in who_all:
			var cop: bool = pvp() and p in game.rush_cops()
			var good: bool = won != cop and not game.level.called_off
			list.append([p, cop, good, not cop and not won and not game.level.called_off and Rush.lost(game.lives, game.gone)])
		_podium.build(key, list, r.size)
	_podium_used = true
	draw_texture_rect(_podium.get_texture(), r, false)


func _draw_end(W: float, H: float, won: bool) -> void:
	draw_rect(Rect2(0, 0, W, H), Color(Ui.INK_1, 1.0))
	var lv: Level = game.level
	var low := H < 560.0      # a phone on its side: everything tighter, one line of numbers
	var hy := H * 0.13 if not low else 44.0
	var ty := H * 0.33 if not low else (118.0 if not pvp() else 94.0)      # where the table starts
	var step := 50.0 if not low else (36.0 if not pvp() else minf(36.0, (H - 58.0 - ty) / game.players.size()))
	var rh := 42.0 if not low else step - 5.0
	if pvp() and not low:      # (two lines a row: what the money was for)
		step = minf(62.0, (H - 92.0 - ty) / game.players.size())
		rh = step - 7.0
	var half := minf(470.0, W / 2 - 24.0)
	var tw := half - (50.0 if not low else 12.0)
	var off: bool = lv.called_off
	var side := "Called off" if off else "Thieves win!" if won else "Guards win!"
	var mine := "  ·  NOBODY WON" if off else "  ·  YOUR SIDE WON" if won != guard() else "  ·  YOUR SIDE LOST"
	if not low:
		_draw_podium(Rect2(0, 8, W, ty - 16), won)
	if pvp():
		var eb := RushPvpUi.headline(self).to_upper() + mine if not RushPvp.final(game.rush_match) else "LAST ROUND  ·  " + side.to_upper().trim_suffix("!") + mine
		Ui.eyebrow(self, Vector2(W / 2 - Ui.eyebrow_w(eb, 14) / 2.0, hy - (42.0 if not low else 28.0)), eb, Gfx.GOLD if won else RushPvpUi.COP.lightened(0.2), 14)
	Ui.display_c(self, Vector2(W / 2, hy), (side if not RushPvp.final(game.rush_match) else RushPvpUi.headline(self)) if pvp() else "Cleaned out!" if won else (("Locked up!" if not crew() else "Everybody locked up!") + (" Only %s short" % money(int(lv.def["target"]) - lv.haul) if lv.haul >= int(lv.def["target"]) * 0.6 else "") if Rush.lost(game.lives, game.gone) else "Called off"), 56 if not low else 32, Gfx.GOLD if won else Gfx.TEXT)
	var stats := [["CARRIED OUT", money(lv.haul)], ["GOAL", money(lv.def["target"])], ["TIME", game.fmt_time(lv.tick)]]
	if pvp():
		stats.append(["CATCHES", str(RushPvp.catches(game.lives)) if heist() else "%d of %d" % [RushPvp.catches(game.lives), RushPvp.goal(game.lives)]])
	if low:
		Gfx.text_c(self, Gfx.bold(), Vector2(W / 2, hy + 30), "%s of %s   ·   %s" % [stats[0][1], stats[1][1], stats[2][1]] + ("   ·   Catches: " + stats[3][1] if pvp() else ""), 15, Gfx.TEXT)
	for i in stats.size() if not low else 0:
		var sx := W / 2 + (i - (stats.size() - 1) / 2.0) * 160.0
		Ui.eyebrow(self, Vector2(sx - Ui.eyebrow_w(stats[i][0], 11) / 2.0, hy + 54), stats[i][0], Gfx.TEXT_DIM.lightened(0.2), 11)
		Ui.display_c(self, Vector2(sx, hy + 74), stats[i][1], 26, Gfx.TEXT)
	var rows: Array = []      # [who, as what, colour, $]
	if pvp():
		rows = RushPvpUi.rows(self)
	elif crew():      # one row per player: all of their bodies together
		for p in game.players:
			var all: Array = (game.ghosts + game.lives).filter(func(a): return a.player == p)
			var sum := 0
			for a in all:
				sum += int(lv.rush_by.get(a.tag, 0))
			rows.append([seat_label(p), Rush.POWERS.get(all[0].power, {"name": "?"})["name"], Gfx.PLAYER[p], sum])
		rows.sort_custom(func(x, y): return x[3] > y[3])
	else:
		for a in game.ghosts + game.lives:
			var P: Dictionary = Rush.POWERS.get(a.power, {"name": "?", "col": Gfx.TEXT})
			rows.append(["You" if not a.is_ghost else "Echo %s" % a.tag.substr(1), P["name"], P["col"], int(lv.rush_by.get(a.tag, 0))])
	for i in rows.size():
		var q: Array = rows[i]
		var y := ty + i * step
		var r := Rect2(W / 2 - half, y, tw, rh)
		y -= (42.0 - rh) / 2.0 if low or not pvp() else 1.0
		var own: bool = crew() and String(q[0]) == "You"      # (your own row: two players can have nearly the same colour)
		Ui.rrect(self, r, Color(q[2], 0.26 if own else 0.14), 12, Color(Gfx.TEXT, 0.9) if own else Color(q[2], 0.5), 2.0 if own else 1.25)
		draw_string(Gfx.bold(), Vector2(r.position.x + 18, y + 27), q[0], HORIZONTAL_ALIGNMENT_LEFT, ((130 if not low else 108) if pvp() else 180) if crew() else 100, 18 if not low else 16, Gfx.TEXT)
		draw_string(Gfx.font(), Vector2(r.position.x + (((150 if not low else 128) if pvp() else 210) if crew() else 120), y + 27), q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18 if not low else 15, q[2])
		if pvp() and not low:
			draw_string(Gfx.font(), Vector2(r.position.x + 18, r.position.y + rh - 9.0), q[5], HORIZONTAL_ALIGNMENT_LEFT, tw - 36, 13, Gfx.TEXT_DIM.lightened(0.35))
		var s := money(q[3]) if not pvp() else money(q[4])
		if pvp() and not low and q[3] != q[4]:      # this round, then the match so far
			var plus := "+" + money(q[3])
			draw_string(Gfx.font(), Vector2(r.end.x - 110 - Gfx.text_w(Gfx.font(), plus, 15), y + 27), plus, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.TEXT_DIM.lightened(0.35))
		draw_string(Gfx.bold(), Vector2(r.end.x - 18 - Gfx.text_w(Gfx.bold(), s, 18), y + 27), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Gfx.GOLD)
	if not paid.is_empty() and not (pvp() and low):      # what it's worth back home
		var bits := ["%s for the hideout fund" % money(paid["fund"]), "Your cut: %s to spend on your look" % money(paid["cut"]), "%d rep" % paid["rep"]]
		if not guard():
			bits.append("Your best haul here!" if paid["new_best"] else "Best here: %s" % money(paid["best"]))
		Gfx.text_c(self, Gfx.font(), Vector2(W / 2, hy + (106.0 if not low else 54.0)), "   ·   ".join(PackedStringArray(bits)), 15 if not low else 13, Gfx.GOLD if won else Gfx.TEXT_DIM.lightened(0.3))
	if not crew():      # alone: how it went
		var me: Actor = game.lives[0] if not game.lives.is_empty() else null
		if me != null:
			var facts := [["Rewinds", me.rewinds], ["Times caught", me.caught], ["Guards flattened", me.floored], ["Alarm level", Rush.level_of(lv)]]
			for i in facts.size():
				var fy := ty + (66.0 if not low else 42.0) + i * (40.0 if not low else 34.0)
				draw_string(Gfx.font(), Vector2(W / 2 - half + 18, fy + 20), facts[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Gfx.TEXT_DIM.lightened(0.3))
				var fv := str(facts[i][1])
				draw_string(Gfx.bold(), Vector2(W / 2 - half + tw - 18 - Gfx.text_w(Gfx.bold(), fv, 18), fy + 20), fv, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Gfx.TEXT)
				draw_rect(Rect2(W / 2 - half + 18, fy + (32.0 if not low else 28.0), tw - 36, 1), Color(1, 1, 1, 0.08))
	_draw_plan(Rect2(W / 2 + (0.0 if not low else 8.0), ty, half - (0.0 if not low else 8.0), 250 if not low else H - ty - 78.0), false)
	if not low:
		Gfx.text_c(self, Gfx.font(), Vector2(W / 2 + 235, ty + 270), ("Your way" if not crew() else "The bright line is your way") + "  ·  Dashed red: the guards' rounds" if not pvp() else "A catch: $%d. A freeze that helps a mate: $%d." % [RushPvp.CATCH, RushPvp.ASSIST], 14, Gfx.TEXT_DIM.lightened(0.3))
		if pvp():
			var robots: int = RushPvp.catches(game.lives) - game.lives.reduce(func(n, a): return n + a.nabbed, 0)
			Gfx.text_c(self, Gfx.font(), Vector2(W / 2 + 235, ty + 290), "Guards share 15% of what is left." + (" The computer guards caught %d." % robots if robots > 0 else ""), 14, Gfx.TEXT_DIM.lightened(0.3))
	if Touch.on:
		_again = _button(Vector2(W / 2 - (0.0 if won or redo_left <= 0 else 110.0), H - 34), again_text(), Gfx.GOLD)
		_menu = Rect2()      # (the corner's Menu, scripts/touch_back.gd)
		if not won and redo_left > 0:
			_redo = _button(Vector2(W / 2 + 130, H - 34), "Play the last loop again")
		return
	var kw1 := Ui.key_hint_w("ENTER", again_text(), 15)
	var kw2 := Ui.key_hint_w("ESC", "Menu", 15)
	var kw4 := 0.0 if game.prog == null or game.net.active else 32.0 + Ui.key_hint_w("H", "Spend your cut", 15)
	var kx := W / 2 - (kw1 + 32.0 + kw2 + kw4) / 2.0
	Ui.key_hint(self, Vector2(kx, H - 54), "ENTER", again_text(), 15)
	_again = Rect2(kx - 8, H - 74, kw1 + 16, 32)
	Ui.key_hint(self, Vector2(kx + kw1 + 32.0, H - 54), "ESC", "Menu", 15)
	if game.prog != null and not game.net.active:
		Ui.key_hint(self, Vector2(kx + kw1 + kw2 + 64.0, H - 54), "H", "Spend your cut", 15)
	if not won and redo_left > 0:
		var kw3 := Ui.key_hint_w("BACKSPACE", "Play the last loop again", 15)
		Ui.key_hint(self, Vector2(W / 2 - kw3 / 2, H - 88), "BACKSPACE", "Play the last loop again", 15)


## Bombs and bangs in the 3D world: plain glowing balls for now.
func _world() -> void:
	if _fx == null or not is_instance_valid(_fx):
		_fx = Node3D.new()
		game.heist.add_child(_fx)
		_bombs.clear()
		_cage = null
		_mark = null
	_cell_and_mark()
	RushPvpUi.world(self, _fx)
	RushHeist.world(self, _fx)
	_van_throws()
	var bs: Array = game.level.rush_bombs
	while _bombs.size() < bs.size():
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		m.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.material_override = mat
		_fx.add_child(m)
		_bombs.append(m)
	for i in _bombs.size():
		var m: MeshInstance3D = _bombs[i]
		m.visible = i < bs.size()
		if not m.visible:
			continue
		var t := int(bs[i]["t"])
		m.position = Heist3D.p3(bs[i]["pos"], 0.25)
		if t > 0:
			m.scale = Vector3.ONE * 0.45
			m.material_override.albedo_color = Color(1, 0.35, 0.2) if (t / 6) % 2 == 0 else Color(0.12, 0.12, 0.14)
		else:
			var k := -t / 30.0
			m.scale = Vector3.ONE * (1.0 + 9.0 * k)
			m.material_override.albedo_color = Color(1, 0.75, 0.3, 0.7 * (1.0 - k))


## In a bin, first person: you look out through the gap under the lid. Hud._draw paints it right over
## the 3D picture, so the drill, the clock and the news stay readable on top.
func _in_slit() -> bool:
	return on() and game.state_name() == "PLAYING" and not game.third_person and game.local_view() != null \
		and game.local_view().actor != null and game.local_view().actor.bin >= 0


func draw_slit(ci: CanvasItem, W: float, H: float) -> void:
	if not _in_slit():
		return
	for r in [Rect2(0, 0, W, H * 0.3), Rect2(0, H * 0.62, W, H * 0.38)]:
		ci.draw_rect(r, Color(0.02, 0.025, 0.03, 0.97))
	for y in [H * 0.3, H * 0.62 - 5]:
		ci.draw_rect(Rect2(0, y, W, 5), Color(0.35, 0.4, 0.4))


## Big loot somebody dropped on the way: where it lies (a bag worth a third of the goal was simply gone).
func _draw_dropped(W: float, H: float, me: Actor, v) -> void:
	var best = null
	for it in game.level.items:
		if it["gone"] or it["carrier"] != null or Rush.worth(it) < 400 or (it["pos"] as Vector2).distance_to(it["start"]) < 24.0 \
				or me.position.distance_to(it["pos"]) < 2.5 * Level.TILE or Rush.near_van(game.level, it["pos"]):
			continue
		if best == null or Rush.worth(it) > Rush.worth(best):
			best = it
	if best == null or me.held != null:
		return
	var txt := "Dropped %s  ·  %d m" % [money(Rush.worth(best)), roundi(me.position.distance_to(best["pos"]) / 16.0)]
	var wp: Vector3 = v.to_screen(Heist3D.p3(best["pos"], 0.9))
	var half := Gfx.text_w(Gfx.bold(), txt, 13) / 2.0 + 24.0
	var at := Vector2(wp.x, clampf(wp.y, 170.0, H * 0.55))
	if wp.z <= 0.0 or wp.x < half or wp.x > W - half:
		var right: bool = wrapf(((best["pos"] as Vector2) - me.position).angle() - v.yaw, -PI, PI) > 0.0
		txt = txt + "  ›" if right else "‹  " + txt
		at = Vector2(W - half - 8.0 if right else half + 8.0, H * 0.5)
	Gfx.pill(self, at, txt, 13, Color(Ui.INK_1, 0.82), Gfx.GOLD, 9)


## What somebody just brought flies out of their paws onto the van's shelf.
func _van_throws() -> void:
	var lv: Level = game.level
	for a in game.lives:
		if not is_instance_valid(a):
			continue
		var now := int(lv.rush_by.get(a.tag, 0))
		var was := int(_brought.get(a.tag, 0))
		_brought[a.tag] = now
		if now <= was or a.cop or game.state_name() != "PLAYING":
			continue
		var left := now - was
		var kinds: Array = []
		for q in [[1000, "bag"], [400, "gold"], [150, "gem"]]:
			while left >= q[0] and kinds.size() < 6:
				kinds.append(q[1])
				left -= q[0]
		var exit := Rush.nearest_exit(lv, a.position)
		var out := -1.0 if exit.x < lv.w * 16.0 else 1.0
		var ys: Array = lv.exit_cells.filter(func(c): return absf(Level.center(c).x - exit.x) < 1.0).map(func(c): return Level.center(c).y)
		var mid: float = (ys.min() + ys.max()) / 2.0      # (through the opening, also when you come from the side)
		var to := Heist3D.p3(Vector2(exit.x, clampf(a.position.y, mid - 9.0, mid + 9.0)), 0.85) + Vector3(out * 0.8, 0, 0)
		for i in kinds.size():
			_van_throw(kinds[i], Heist3D.p3(a.position + a.facing * 8.0, 0.75), to + Vector3(0, 0, (i - (kinds.size() - 1) / 2.0) * 0.2), i * 0.09)


func _van_throw(kind: String, from: Vector3, to: Vector3, wait: float) -> void:
	var n := Node3D.new()
	_fx.add_child(n)
	match kind:
		"gem":
			PropParts.attach(n, {"main": PropParts.jewel()})
			n.scale = Vector3.ONE * 0.6
		"gold": PropParts.attach(n, PropParts.get_part("gold_bar"))
		_: PropParts.attach(n, PropParts.get_part("loot_bag"))
	n.position = from
	n.visible = false
	var t := n.create_tween()
	t.tween_interval(wait + 0.01)
	t.tween_callback(n.show)
	t.tween_method(func(k: float):
		n.position = from.lerp(to, k) + Vector3(0, 0.55 * sin(k * PI), 0)
		n.rotation = Vector3(0, k * 4.0, 0), 0.0, 1.0, 0.45)
	t.tween_interval(0.5)
	t.tween_property(n, "scale", Vector3.ONE * 0.01, 0.2)      # (the shelf itself fills up too)
	t.tween_callback(n.queue_free)


static func _bar(parent: Node3D, mesh: Mesh, at: Vector3, col: Color, glow := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = 0.6
	mat.roughness = 0.35
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = glow
	m.material_override = mat
	m.position = at
	parent.add_child(m)
	return m


## The cell (a round cage), and a ring on the floor where a rewind would take you.
func _cell_and_mark() -> void:
	if _cage == null:
		_cage = Node3D.new()
		_cage.position = Heist3D.p3(Rush.cell_at(game.level), 0.0)
		_fx.add_child(_cage)
		var rod := CylinderMesh.new()
		rod.top_radius = 0.045
		rod.bottom_radius = 0.045
		rod.height = 2.5
		rod.radial_segments = 8
		for i in 12:
			var d := Vector2.from_angle(i * TAU / 12) * 1.0
			_bar(_cage, rod, Vector3(d.x, 1.25, d.y), Color(0.55, 0.6, 0.7))
		for y in [0.06, 2.5]:
			_bar(_cage, Cute.torus(0.94, 1.08), Vector3(0, y, 0), Color(0.95, 0.72, 0.3), 0.25)
	if _mark == null:
		_mark = Node3D.new()
		_fx.add_child(_mark)
		_bar(_mark, Cute.torus(0.42, 0.5), Vector3(0, 0.06, 0), Color(0.4, 0.85, 1.0), 1.6)
		_bar(_mark, Cute.torus(0.2, 0.25), Vector3(0, 0.06, 0), Color(0.4, 0.85, 1.0), 1.6)
	var me: Actor = game.local_view().actor
	_mark.visible = me != null and game.state_name() == "PLAYING" and Rush.can_rewind(me) and me.hist[0].distance_to(me.position) > 24.0
	if _mark.visible:
		_mark.position = Heist3D.p3(me.hist[0], 0.0)
		_mark.rotation.y = -Gfx.now() * 2.0
	if me != null:
		if me.back_cd > _seen_cd + 30:
			_back_at = Gfx.now()
			game.local_view().yaw = me.back_yaw      # (the camera comes back with you)
		_seen_cd = me.back_cd
		if me.grab_t > Rush.GRAB / 3 and not me.cop:      # (grabbed from behind: you look round at who it is)
			var by: Vector2 = game.lives[me.grab_cop].position if me.grab_cop >= 0 else game.level.guards[me.grab_by]["pos"]
			if by.distance_to(me.position) > 1.0:
				game.local_view().yaw = lerp_angle(game.local_view().yaw, (by - me.position).angle(), 1.0 - exp(-10.0 * get_process_delta_time()))
