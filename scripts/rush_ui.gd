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
const FINALE := 7.0            # s: the winning loop once more, on the plan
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
var _fx: Node3D = null
var _bombs: Array = []
var _booms: Array = []


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func on() -> bool:
	return game != null and game.level != null and game.level.rush


func drafting() -> bool:
	return on() and game.state_name() == "BRIEFING" and not game.pause_open and not game.settings_open


func offer() -> Array:
	return Rush.offer_for(game.level_seed, game.loop_no, seat(), game.recordings)


## The local player's seat, and how an echo is called: "2" alone, "B2" in a crew.
func seat() -> String:
	return Gfx.SEATS[game.net.local_idx] if game.net.active else "A"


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
	var o := offer()
	sel = clampi(i, 0, o.size() - 1)
	game._play_ui("button")
	game.net.request("pick", Gfx.SEATS.find(seat()) | (Rush.POWERS.keys().find(o[sel]) << 3))


func _process(_d: float) -> void:
	visible = game != null and on() and not game.pause_open and not game.settings_open
	if visible:
		queue_redraw()
	if on():
		_world()


func _input(event: InputEvent) -> void:
	if game == null or game.test_mode:
		return
	if game.state_name() == "TITLE" and not game.net.active and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_R and game.intro == null and not game.settings_open and (game.prog == null or game.prog.hideout == null or not game.prog.hideout.visible):
		start()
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
		for i in _cards.size():
			if (_cards[i][1] as Rect2).has_point(p):
				pick(i)
		get_viewport().set_input_as_handled()


## The result's button: the same place again, or after a win the next one.
func again() -> void:
	start(Rush.building_of(game.level_seed) + (1 if game.state_name() == "WON" else 0))


func again_text() -> String:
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


func start(building := -1) -> void:
	if not game.net.active:
		game.set_players(1)
	if not game.net.active or game.net.is_host:
		game.modes.use_standard()
	game.net.request("level", game.level_arg(Rush.JOB) if building < 0 else Rush.JOB | (Rush.seed_for(building) << 8))      # (a crew: the host deals the seed)


## Before the first loop: another building. After a win: on to the next one.
func can_switch() -> bool:
	return drafting() and game.loop_no == 1 and game.recordings.is_empty()


func step(d: int) -> void:
	game._play_ui("lever", -14.0, 1.6)
	start(Rush.building_of(game.level_seed) + d)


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
		var txt := "%s: %s" % [seat_label(p), P["name"] if not P.is_empty() else "Choosing…"]
		if sum > 0:
			txt += "  +%s" % money(sum)      # (what their echoes bring in)
		var col: Color = P.get("col", Gfx.TEXT_DIM.lightened(0.2))
		Gfx.pill(self, Vector2(W / 2 + (i - (n - 1) / 2.0) * minf(290.0, (W - 60.0) / n), 104), txt, 14, Color(col, 0.18), col, 12)


func _draw() -> void:
	_again = Rect2()
	_redo = Rect2()
	_menu = Rect2()
	_prev = Rect2()
	_next = Rect2()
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
	Ui.display_c(self, Vector2(W / 2, 40), "Loop %d of %d: who are you this time?" % [game.loop_no, game.max_loops()], 34, Gfx.TEXT)
	var last := 0
	for r in game.recordings:
		last += int(r.get("earned", 0))
	var line := "Carry out %s in one loop. Every loop, all your earlier selves rob the place with you." % money(goal)
	if game.loop_no > 1:
		line = "Your echoes bring in about %s on their own. You need %s in one loop." % [money(last), money(goal)]
	Gfx.text_c(self, Gfx.font(), Vector2(W / 2, 74), line, 16, Gfx.TEXT_DIM.lightened(0.3))
	if can_switch():      # which building: part of the plan
		var nm := "%s   %d / %d" % [game.level.def["name"], Rush.building_of(game.level_seed) + 1, Rush.BUILDINGS.size()]
		var nw := Gfx.text_w(Gfx.heading(), nm, 20)
		var ny := 104.0 if not crew() else 14.0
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
	var n: int = game.recordings.size() if not crew() else 0
	for i in n:
		var r: Dictionary = game.recordings[i]
		var P: Dictionary = Rush.POWERS.get(String(r.get("power", "")), {"name": "?", "col": Gfx.TEXT})
		Gfx.pill(self, Vector2(W / 2 + (i - (n - 1) / 2.0) * minf(232.0, (W - 60.0) / n), 104), "Echo %d  %s  %s" % [r["loop"], P["name"], money(int(r.get("earned", 0)))], 14, Color(P["col"], 0.18), P["col"], 12)
	_draw_plan(Rect2(W / 2 - 440, 366, 880, H - 366 - 40))
	var o := offer()
	var cw := minf(290.0, (W - 120.0) / 3.0)
	var ch := 196.0
	_cards.clear()
	for i in o.size():
		var P: Dictionary = Rush.POWERS[o[i]]
		var k := Ui.ease_out_back(clampf((t - i * 0.07) / 0.3, 0.0, 1.0))
		var r := Rect2(W / 2 + (i - 1) * (cw + 24) - cw / 2, 140.0 + (1.0 - k) * 60 - (6 if i == sel else 0), cw, ch)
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
		var y := r.position.y + 146.0
		for s in _wrap(String(P["line"]).replace("press F", "press Throw" if Touch.on else "press " + GameSettings.inst().hint("p1_throw")), 15, cw - 36):
			Gfx.text_c(self, Gfx.font(), Vector2(c.x, y), s, 15, Gfx.TEXT_DIM.lightened(0.35))
			y += 21
		Gfx.pill(self, Vector2(c.x, r.end.y - 2), str(i + 1) if not mine else "Yours", 16, P["col"], Ui.INK_1, 14)
	Gfx.text_c(self, Gfx.font(), Vector2(W / 2, H - 20), ("Starting in %d…" % ceili(game.go_count_at - Gfx.now()) if game.go_count_at > Gfx.now() \
		else "Waiting for the others. You can still change your mind." if game.rush_picks.has(seat()) \
		else ("Tap a card. Your echo keeps the power for good." if Touch.on else "Press 1, 2 or 3, or click a card. Your echo keeps the power for good." + ("   W / S: another building." if can_switch() else ""))) \
		+ ("   Backspace: play loop %d again (once per run)." % (game.loop_no - 1) if redo_left > 0 and not game.recordings.is_empty() and not Touch.on else ""), 15, Gfx.TEXT_DIM.lightened(0.2))
	if Touch.on:
		if redo_left > 0 and not game.recordings.is_empty():
			_redo = _button(Vector2(W - 120, H - 30), "Play loop %d again" % (game.loop_no - 1))
		_menu = _button(Vector2(60, 30), "Menu")


## A plate big enough for a thumb; returns where it is.
func _button(c: Vector2, txt: String, col := Gfx.TEXT) -> Rect2:
	var w := Gfx.text_w(Gfx.bold(), txt, 16) + 36.0
	var r := Rect2(c.x - w / 2, c.y - 22, w, 44)
	Ui.rrect(self, r, Color(col, 0.14), 14, Color(col, 0.6), 1.5)
	Gfx.text_c(self, Gfx.bold(), c, txt, 16, col)
	return r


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
		draw_rect(Rect2(o + Vector2(dr["cell"]) * s, Vector2(s, s)).grow(-0.5), Color(0.95, 0.5, 0.25) if weak else _ch(dr["chs"][0]))
	for p in lv.plates:
		draw_circle(at.call(Level.center(p["cell"])), s * 0.5, _ch(p["ch"]))
		draw_arc(at.call(Level.center(p["cell"])), s * 0.75, 0, TAU, 20, _ch(p["ch"]), 1.5, true)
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
		for i in range(0, end, 12):
			pts.append(at.call(path[i]))
		if _replay >= 0 and end > 0:
			pts.append(at.call(path[end - 1]))
		if pts.size() > 1:
			draw_polyline(pts, Color(b[1], 0.75 if _replay < 0 else 0.35), 1.75, true)
		if _replay >= 0 and end > 0:
			draw_circle(pts[-1], s * 0.34, b[1])
			if not b[3]:
				draw_arc(pts[-1], s * 0.5, 0, TAU, 24, Color.WHITE, 2.0, true)
		for d in b[2]:
			if _replay < 0 or int(d[0]) <= _replay:
				for id in d[1]:
					out[id] = true
	for it in lv.items:
		var p: Vector2 = at.call(it["pos"] if not ended else it["start"])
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
	for row in [[Color(0.55, 0.92, 1.0), "Jewel  $150"], [Gfx.GOLD, "Gold bar  $400, one at a time"], [Color(0.88, 0.9, 0.95), "Safe  $1,000, hold E to open"],
			[Color(0.95, 0.5, 0.25), "Cracked door: a Bruiser or a bomb"], [_ch(lv.plates[0]["ch"]), "Vault door and its floor plate" if lv.def["opens"].values() == ["the vault"] else "Locked door and its floor plate"], [Gfx.GOOD, "Your van, where you start"], [Color(1.0, 0.35, 0.35), "Guards and their rounds"]]:
		Ui.rrect(self, Rect2(x, y - 6, 12, 12), row[0], 3)
		draw_string(Gfx.font(), Vector2(x + 22, y + 5), row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.TEXT)
		y += 21.0
	var hint := String(lv.def["about"]) + " A guard in your way? %s shoves him over." % GameSettings.inst().hint("p1_throw").capitalize()
	if not game.recordings.is_empty():
		hint = "Faded loot: an echo takes it. Lines: where they walk."
		for h in holds():
			hint += " Echo %s holds %s open while the clock shows %s to %s." % [who(h[0]), lv.def["opens"][h[3]], game.fmt_time(game.loop_ticks - h[1]), game.fmt_time(game.loop_ticks - h[2])]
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


func _draw_play(W: float, H: float) -> void:
	var lv: Level = game.level
	var goal: int = lv.def["target"]
	if lv.haul != _haul:
		if lv.haul > _haul:
			_haul_at = Gfx.now()
		_haul = lv.haul
	var b := Ui.bump(Gfx.now() - _haul_at)
	var top: float = game.hud._top_stack_y() + 24.0
	var r := Rect2(W / 2 - 150, top, 300, 32)
	Ui.rrect(self, r, Color(Ui.INK_1, 0.86), 20, Color(Gfx.GOLD, 0.4 + 0.6 * b), 1.5)
	var k := clampf(float(lv.haul) / goal, 0.0, 1.0)
	if k > 0.03:
		Ui.rrect(self, Rect2(r.position + Vector2(4, 4), Vector2((r.size.x - 8) * k, 24)), Color(Gfx.GOLD, 0.4 + 0.4 * b), 12)
	Gfx.text_c(self, Gfx.bold(), r.get_center(), "%s / %s" % [money(lv.haul), money(goal)], int(18 + 4 * b), Gfx.TEXT)
	var me: Actor = game.local_view().actor
	if me == null:
		return
	# one row under it: the power, then the pockets (they used to hang over the hands and the prompt)
	var P: Dictionary = Rush.POWERS.get(me.power, {})
	var mx := Rush.pocket_max(me)
	var full := me.pocket.size() >= mx
	var name := ("Pockets full: run to the van!" if full else String(P.get("name", "")) + (": bomb used" if me.bombed else ""))
	var fg: Color = Gfx.GOLD if full else P.get("col", Gfx.TEXT)
	var nw := Gfx.text_w(Gfx.bold(), name, 13)
	var rw := nw + 18.0 + mx * 20.0 + 24.0
	var rr := Rect2(W / 2 - rw / 2, top + 38.0, rw, 24)
	Ui.rrect(self, rr, Color(Ui.INK_1, 0.8), 12, Color(fg, 0.5), 1.25)
	draw_string(Gfx.bold(), Vector2(rr.position.x + 12, rr.position.y + 16.5), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, fg)
	for i in mx:
		var c := Vector2(rr.position.x + 12 + nw + 18 + i * 20 + 8, rr.get_center().y)
		var pts := PackedVector2Array([c + Vector2(-7, -2), c + Vector2(-4, -7), c + Vector2(4, -7), c + Vector2(7, -2), c + Vector2(0, 7)])
		if i < me.pocket.size():
			draw_colored_polygon(pts, Color(0.5, 0.9, 1.0))
		pts.append(pts[0])
		draw_polyline(pts, Color(1, 1, 1, 0.5), 1.25, true)
	if me.down > 0:
		draw_rect(Rect2(0, 0, W, H), Color(0.3, 0.02, 0.05, 0.35))
		Ui.display_c(self, Vector2(W / 2, H * 0.42), "Flattened!", 54, Gfx.TEXT)
		Gfx.text_c(self, Gfx.font(), Vector2(W / 2, H * 0.42 + 42), ("Up again in %d s. Your loot is on the floor" if me.spilled else "Up again in %d s") % ceili(me.down / 60.0), 18, Gfx.TEXT)
	# who is who: each echo's power over its head, guards on the floor
	var v = game.local_view()
	# what the nearest loot is worth, or which echo comes back for it
	var vault := ""
	for h in holds():
		if lv.latched.get(h[3], false):
			continue
		if lv.tick >= h[1] and lv.tick < h[2]:
			vault = "Echo %s holds %s open: %d s" % [who(h[0]), lv.def["opens"][h[3]], ceili((h[2] - lv.tick) / 60.0)]
			break
		elif lv.tick < h[1]:
			vault = "Echo %s opens %s in %d s" % [who(h[0]), lv.def["opens"][h[3]], ceili((h[1] - lv.tick) / 60.0)]
			break
	for p in lv.plates:
		if p["cell"] == me.cell() and not lv.latched.get(p["ch"], false):
			vault = "You hold %s open. Your echo will too" % lv.def["opens"][p["ch"]]
	if me.safe > 0:
		vault = "Nobody can flatten you for %d s: run!" % ceili(me.safe / 60.0)
	if vault != "" and me.down == 0:
		Gfx.pill(self, Vector2(W / 2, top + 78.0), vault, 13, Color(Ui.INK_1, 0.8), Color(0.55, 0.75, 1.0), 10)
	var near: Array = lv.items.filter(func(it): return not it["gone"] and it["carrier"] == null and Rush.value(it["kind"]) > 0 \
		and me.position.distance_to(it["pos"]) < 300.0 and lv._reach(me.position, it["pos"]))
	near.sort_custom(func(p, q): return me.position.distance_squared_to(p["pos"]) < me.position.distance_squared_to(q["pos"]))
	var used: Array = [Rect2(W / 2 - 160, 0, 320, top + 92.0), Rect2(W / 2 - 150, H / 2 - 40, 300, 150)]
	if me.down > 0:      # (nothing over "Flattened!")
		used.append(Rect2(W / 2 - 220, H * 0.42 - 50, 440, 120))
	if DesignHud.tips_end > 0.0:
		used.append(Rect2(W / 2 - 350, 0, 700, DesignHud.tips_end + 4.0))
	for it in near.slice(0, 5):
		var ip: Vector3 = v.to_screen(Heist3D.p3(it["pos"], 1.1))
		if ip.z <= 0.0:
			continue
		var taker := String(lv.rush_claims.get(it["id"], ""))
		var txt := "Echo %s takes this" % who(taker) if taker != "" else money(Rush.value(it["kind"]))
		var tw := Gfx.text_w(Gfx.bold(), txt, 12) + 16.0
		var tr := Rect2(ip.x - tw / 2, ip.y - 10, tw, 20)
		if used.any(func(q): return (q as Rect2).intersects(tr)):
			continue
		used.append(tr)
		var tc: Color = Gfx.GHOST_TINT if taker != "" else Gfx.GOLD
		Gfx.pill(self, Vector2(ip.x, ip.y), txt, 12, Color(Ui.INK_1, 0.7), tc, 8)
	# a guard within reach of a shove
	if me.down == 0 and me.held == null and me.shove_cd == 0 and not (me.power == "bomber" and not me.bombed) and me.power != "bruiser":
		for g in lv.guards:
			var gs: Vector2 = g["pos"] - me.position
			if int(g["sleep_t"]) == 0 and gs.length() < Rush.SHOVE and gs.normalized().dot(me.facing) > 0.2 \
					and lv._reach(me.position, g["pos"]) and v.to_screen(Heist3D.p3(g["pos"], 1.0)).z > 0.0:
				var sk := Ui.key_hint_w(GameSettings.inst().hint("p1_throw"), "Shove him!", 16)
				Ui.rrect(self, Rect2(W / 2 - sk / 2 - 12, H / 2 - 62, sk + 24, 32), Color(Ui.INK_1, 0.88), 14, Color(Gfx.GOLD, 0.8), 1.5)
				Ui.key_hint(self, Vector2(W / 2 - sk / 2, H / 2 - 40), GameSettings.inst().hint("p1_throw"), "Shove him!", 16)
				break
	# a guard after you whom you can't see: which way he comes from
	if me.down == 0:
		for g in lv.guards:
			var gt: Vector2 = g["pos"] - me.position
			var rel := wrapf(gt.angle() - v.yaw, -PI, PI)
			if g.get("watching") == me and gt.length() < 260.0 and absf(rel) > deg_to_rad(48.0):
				var side := 1.0 if rel > 0.0 else -1.0
				var behind := absf(rel) > deg_to_rad(130.0)
				var pc := Vector2(W / 2 + side * minf(W * 0.34, 400.0), H * 0.5)
				var pulse := 0.75 + 0.25 * sin(Gfx.now() * 12.0) * (0.0 if Gfx.calm_fx else 1.0)
				Ui.arrow_head(self, pc + Vector2(side * 74.0, 0), 0.0 if side > 0.0 else PI, 14.0, Color(Gfx.DANGER.lightened(0.15), pulse))
				Gfx.pill(self, pc, "Guard behind you!" if behind else "Guard!", 15, Color(Ui.INK_1, 0.85), Gfx.DANGER.lightened(0.2), 10)
				break
	for g in game.ghosts:
		var sp: Vector3 = v.to_screen(Heist3D.p3(g.position, 2.25))
		if sp.z > 0.9 and sp.z < 16.0 and POWER_OK(g) and lv._clear_line(me.position, g.position) and not used.any(func(q): return (q as Rect2).has_point(Vector2(sp.x, sp.y))):
			var Q: Dictionary = Rush.POWERS[g.power]
			Gfx.pill(self, Vector2(sp.x, sp.y), Q["name"] if g.down == 0 else "Ouch!", 12, Color(Q["col"], 0.3), Q["col"], 8)


static func POWER_OK(a: Actor) -> bool:
	return Rush.POWERS.has(a.power)


## Everyone in the loop just played: [path, colour, deliveries [[tick, ids], ...], is an echo].
func _bodies() -> Array:
	if not _bodies_memo.is_empty():
		return _bodies_memo
	for rec in game.recordings:
		_bodies_memo.append([rec["path"], Rush.POWERS.get(String(rec.get("power", "")), {"col": Gfx.TEXT})["col"], rec["banked"], true])
	for i in game.lives.size():
		if i < game.cur.size():
			_bodies_memo.append([game.cur[i]["path"], Rush.POWERS.get(game.lives[i].power, {"col": Gfx.TEXT})["col"], game.lives[i].banked, false])
	return _bodies_memo


func finale_on() -> bool:
	return on() and game.state_name() == "WON" and Gfx.now() - finale_at < FINALE


## The whole robbery once more in a few seconds: every one of you at once, the money adding up.
func _draw_finale(W: float, H: float) -> void:
	var lv: Level = game.level
	var k := clampf((Gfx.now() - finale_at - 0.5) / (FINALE - 2.0), 0.0, 1.0)
	_replay = int(k * lv.tick)
	draw_rect(Rect2(0, 0, W, H), Color(Ui.INK_1, 1.0))
	var sum := 0
	var fresh := 0.0
	for b in _bodies():
		for d in b[2]:
			if int(d[0]) <= _replay:
				for id in d[1]:
					sum += Rush.value(lv.items[id]["kind"])
				fresh = maxf(fresh, 1.0 - (_replay - int(d[0])) / 60.0)
	if k >= 1.0:
		sum = lv.haul
	if sum > _last_sum and _last_sum >= 0:
		game._play_ui("coin", -8.0, 1.0 + 0.5 * k)
	_last_sum = sum
	Gfx.text_c(self, Gfx.font(), Vector2(W / 2, 30), "All %d of you, one loop" % _bodies().size(), 18, Gfx.TEXT_DIM.lightened(0.3))
	Ui.display_c(self, Vector2(W / 2, 74), money(sum), int(48 + 8 * fresh * (0.0 if Gfx.calm_fx else 1.0)), Gfx.GOLD)
	var bw := minf(W - 120.0, (H - 180.0) * 2.0)
	_draw_plan(Rect2(W / 2 - bw / 2, 112, bw, bw / 2), false)
	Gfx.text_c(self, Gfx.font(), Vector2(W / 2, H - 26), "Tap to skip" if Touch.on else "Any key: skip", 14, Gfx.TEXT_DIM)
	_replay = -1


func _draw_end(W: float, H: float, won: bool) -> void:
	draw_rect(Rect2(0, 0, W, H), Color(Ui.INK_1, 1.0))
	var lv: Level = game.level
	Ui.display_c(self, Vector2(W / 2, H * 0.13), "Cleaned out!" if won else "Out of loops", 56, Gfx.GOLD if won else Gfx.TEXT)
	var stats := [["CARRIED OUT", money(lv.haul)], ["GOAL", money(lv.def["target"])], ["LOOP", "%d / %d" % [game.loop_no, game.max_loops()]]]
	for i in stats.size():
		var sx := W / 2 + (i - 1) * 160.0
		Ui.eyebrow(self, Vector2(sx - Ui.eyebrow_w(stats[i][0], 11) / 2.0, H * 0.13 + 54), stats[i][0], Gfx.TEXT_DIM.lightened(0.2), 11)
		Ui.display_c(self, Vector2(sx, H * 0.13 + 74), stats[i][1], 26, Gfx.TEXT)
	var rows: Array = []      # [who, as what, colour, $]
	if crew():      # one row per player: all of their bodies together
		for p in game.players:
			var all: Array = (game.ghosts + game.lives).filter(func(a): return a.player == p)
			var sum := 0
			for a in all:
				sum += int(lv.rush_by.get(a.tag, 0))
			rows.append([seat_label(p), "With %d echo%s" % [all.size() - 1, "" if all.size() == 2 else "es"], Gfx.PLAYER[p], sum])
		rows.sort_custom(func(x, y): return x[3] > y[3])
	else:
		for a in game.ghosts + game.lives:
			var P: Dictionary = Rush.POWERS.get(a.power, {"name": "?", "col": Gfx.TEXT})
			rows.append(["You" if not a.is_ghost else "Echo %s" % a.tag.substr(1), P["name"], P["col"], int(lv.rush_by.get(a.tag, 0))])
	for i in rows.size():
		var q: Array = rows[i]
		var y := H * 0.33 + i * 50
		var r := Rect2(W / 2 - 470, y, 420, 42)
		Ui.rrect(self, r, Color(q[2], 0.14), 12, Color(q[2], 0.5), 1.25)
		draw_string(Gfx.bold(), Vector2(r.position.x + 18, y + 27), q[0], HORIZONTAL_ALIGNMENT_LEFT, 180 if crew() else 100, 18, Gfx.TEXT)
		draw_string(Gfx.font(), Vector2(r.position.x + (210 if crew() else 120), y + 27), q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, q[2])
		var s := money(q[3])
		draw_string(Gfx.bold(), Vector2(r.end.x - 18 - Gfx.text_w(Gfx.bold(), s, 18), y + 27), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Gfx.GOLD)
	if not paid.is_empty():      # what it's worth back home
		var bits := ["%s for the hideout fund" % money(paid["fund"]), "%s for you" % money(paid["cut"]), "%d rep" % paid["rep"]]
		bits.append("Your best haul here!" if paid["new_best"] else "Best here: %s" % money(paid["best"]))
		Gfx.text_c(self, Gfx.font(), Vector2(W / 2, H * 0.13 + 106), "   ·   ".join(PackedStringArray(bits)), 15, Gfx.GOLD if won else Gfx.TEXT_DIM.lightened(0.3))
	_draw_plan(Rect2(W / 2 + 0, H * 0.33, 470, 250), false)
	Gfx.text_c(self, Gfx.font(), Vector2(W / 2 + 235, H * 0.33 + 262), "Where everyone went", 14, Gfx.TEXT_DIM.lightened(0.3))
	if Touch.on:
		_again = _button(Vector2(W / 2 - 130, H - 40), again_text(), Gfx.GOLD)
		_menu = _button(Vector2(W / 2 + 60, H - 40), "Menu")
		if not won and redo_left > 0:
			_redo = _button(Vector2(W / 2 + 230, H - 40), "Play the last loop again")
		return
	var kw1 := Ui.key_hint_w("ENTER", again_text(), 15)
	var kw2 := Ui.key_hint_w("ESC", "Menu", 15)
	var kx := W / 2 - (kw1 + 32.0 + kw2) / 2.0
	Ui.key_hint(self, Vector2(kx, H - 54), "ENTER", again_text(), 15)
	_again = Rect2(kx - 8, H - 74, kw1 + 16, 32)
	Ui.key_hint(self, Vector2(kx + kw1 + 32.0, H - 54), "ESC", "Menu", 15)
	if not won and redo_left > 0:
		var kw3 := Ui.key_hint_w("BACKSPACE", "Play the last loop again", 15)
		Ui.key_hint(self, Vector2(W / 2 - kw3 / 2, H - 88), "BACKSPACE", "Play the last loop again", 15)


## Bombs and bangs in the 3D world: plain glowing balls for now.
func _world() -> void:
	if _fx == null or not is_instance_valid(_fx):
		_fx = Node3D.new()
		game.heist.add_child(_fx)
		_bombs.clear()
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
