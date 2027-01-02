extends "res://tests/playtest/github_shots.gd"
## The Take It Back trailer: short scenes of the real game, staged and played by bots, with big captions.
## Recorded by Godot's movie writer in two halves (part=1, part=2) and cut by rush_trailer.py (which also lays
## the game's music under it).

var _top: CanvasLayer
var _pic: TextureRect
var _ink: Control
var _cap := ""
var _cap_f := 0
var _card := 0      # 1 title, 2 end
var _cuts: Array = []
var _from := 0


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
	_top = CanvasLayer.new()
	_top.layer = 90
	root.add_child(_top)
	_pic = TextureRect.new()
	_pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_top.add_child(_pic)
	_ink = Control.new()
	_ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ink.draw.connect(_paint)
	_top.add_child(_ink)
	var part := "2" if "part=2" in OS.get_cmdline_user_args() else "1"
	if part == "1":
		await _first(Rush.base(3))
	else:
		await _second(Rush.base(3))
	var f := FileAccess.open("res://build/trailer/cuts_%s.json" % part, FileAccess.WRITE)
	f.store_string(JSON.stringify(_cuts))
	f.close()
	quit()


func _first(bank: int) -> void:
	# ---- title: the crew in the bank
	await _load(3, bank | 1)
	game.third_person = true
	_hold = {0: [Vector2(8.4, 9.0), 0.0], 1: [Vector2(10.0, 8.35), PI - 0.15], 2: [Vector2(10.1, 9.55), PI + 0.35]}
	await _roll(40, true, func(i): _look(0.0, -0.1))
	_card = 1
	await _take("title", 200, true, func(i): _look(-0.12 + i * 0.0012, -0.1))
	_card = 0
	# ---- a round by a bot
	_hold = {}
	await _load(1, Rush.base(0) | 1)
	game.third_person = false
	for g in game.level.guards:
		g["sleep_t"] = 1 << 20
	for i in 700:      # (on to where there is something in its hands)
		_bot()
		if Rush.loaded(game.lives[0]):
			break
	for i in 30:
		await process_frame
		_bot()
	_cap = "Grab the loot. Fill the van."
	await _take("loot", 330, false, func(i): pass, true)
	# ---- grabbed, and taken back
	await _load(1, Rush.base(0) | 1)
	var me: Actor = game.lives[0]
	var g0: Dictionary = game.level.guards[0]
	_hold = {0: [Vector2(4.5, 6.5), 0.0]}
	await _roll(50, false, func(i): _look(0.0, -0.1))
	var walk := func(i):
		_hold[0][0] = Vector2(4.5 + minf(i, 250) * 0.018, 6.5)
		_look(0.0, -0.1)
		_guard(0, Vector2(13.5 - minf(i, 250) * 0.0155, 6.5), Vector2.LEFT)
	await _roll(130, false, walk)
	_cap = "Caught?"
	await _take("caught", 120, false, func(i): walk.call(i + 130))
	_hold = {}
	me.grab_t = Rush.GRAB
	me.grab_by = 0
	await _take("grab", 30, false, func(i): _guard(0, me.position / 32.0 + Vector2(0.9, 0), Vector2.LEFT))
	_cap = "Take it back."
	await _take("back", 130, false, func(i): _guard(0, Vector2(9.9, 6.5), Vector2.LEFT), false, Actor.CRACK)
	# ---- a shove
	_hold = {0: [Vector2(6.0, 6.5), 0.0]}
	me.shove_cd = 0
	me.safe = 0
	await _roll(20, false, func(i):
		_look(0.0, -0.1)
		_guard(0, Vector2(7.2, 6.5), Vector2.LEFT))
	_cap = "Or shove him over."
	await _take("shove", 25, false, func(i):
		_look(0.0, -0.1)
		_guard(0, Vector2(7.2, 6.5), Vector2.LEFT))
	g0["sleep_t"] = 0
	await _take("shove2", 110, false, func(i): _look(0.0, -0.1), false, 1 << 30)


func _second(bank: int) -> void:
	# ---- the bank: drill, vault, bin
	await _load(3, bank | 1)
	var lv: Level = game.level
	lv.rush_drill["on"] = true
	lv.rush_drill["t"] = 1100
	_hold = {0: [Vector2(30.3, 15.3), 0.0], 1: [Vector2(31.2, 11.8), PI / 2 + 0.3], 2: [Vector2(30.3, 12.9), PI / 2]}
	await _roll(50, true, func(i): _look(-0.95, -0.12))
	_cap = "Plan a heist together."
	await _take("drill", 150, true, func(i): _look(-0.95 - i * 0.0012, -0.12))
	game.third_person = true
	lv.rush_drill["on"] = false
	lv.latched[1] = true
	_hold = {0: [Vector2(35.3, 14.6), 0.0], 1: [Vector2(38.2, 12.6), PI - 0.2], 2: [Vector2(37.9, 14.9), PI + 0.2]}
	await _roll(60, true, func(i): _look(0.0, -0.12))
	_cap = "Empty the vault."
	await _take("vault", 140, true, func(i): _look(-0.1 + i * 0.0015, -0.12))
	game.third_person = false
	_hold = {1: [Vector2(3.0, 12.0), 0.0], 2: [Vector2(3.0, 13.0), 0.0]}
	game.lives[0].position = Level.center(Vector2i(20, 9))
	RushHeist.use_bin(lv, game.lives[0])
	var bin := func(i):
		_look(PI + 0.25, -0.05)
		_guard(0, Vector2(17.0 + i * 0.012, 8.7), Vector2.RIGHT)
	await _roll(50, false, func(i): bin.call(0))
	_cap = "Hide in the bin."
	await _take("bin", 150, false, bin)
	game.lives[0].bin = -1
	# ---- the museum: the statue, then the dark
	await _load(3, Rush.base(4) | 1)
	lv = game.level
	lv.latched[1] = true
	var q: Dictionary = lv.rush_statue
	game.third_person = true
	_hold = {2: [Vector2(3.0, 12.0), 0.0]}
	q["moved"] = true
	var carry := func(i):
		var c := Vector2(9.0 + i * 0.012, 7.5)
		q["pos"] = c * 32.0
		q["by"] = [0, 1]
		_hold[0] = [c + Vector2(-0.3, -0.85), 0.0]
		_hold[1] = [c + Vector2(-0.3, 0.85), 0.0]
		_look(0.45, -0.14)
	await _roll(60, true, func(i): carry.call(0))
	_cap = "Two to carry it."
	await _take("statue", 190, true, carry)
	lv._actors = game.lives
	RushHeist.lights_out(lv)
	game.freeze_ticks = 0
	_cap = "Then the lights go out."
	await _take("dark", 170, true, func(i): carry.call(190 + i))
	# ---- a guard player
	await _load(4, bank | 1 | RushPvp.BIT)
	lv = game.level
	lv.tick = 2000
	var cop: int = range(4).filter(func(i): return game.lives[i].cop)[0]
	var thief: int = range(4).filter(func(i): return not game.lives[i].cop)[0]
	for v in game.views:
		v.actor = game.lives[cop]
	for i in 4:
		_hold[i] = [Vector2(3.0, 12.0 + i * 0.5), 0.0]
	var chase := func(i):
		_hold[cop] = [Vector2(6.0 + minf(i, 110) * 0.02, 9.0), 0.0]
		_hold[thief] = [Vector2(8.8 + minf(i, 110) * 0.02, 8.8), 0.1]
		_look(0.0, -0.1)
		if i == 110:
			game.lives[thief].ice = 400
	await _roll(50, true, func(i): chase.call(0))
	_cap = "Or play the guard."
	await _take("guard", 200, true, chase)
	_hold = {}
	# ---- the result page
	await _load(3, bank | 1)
	game.level.haul = int(game.level.def["target"]) + 900
	game.level.tick = 60 * 312
	game.level.rush_by = {"A": 5600, "B": 4700, "C": 3600}
	game.state = game.State.WON
	_pic.visible = false
	_cap = ""
	await _wait(3)
	_from = Engine.get_process_frames()
	await _wait(170)
	_cuts.append(["won", _from, Engine.get_process_frames()])
	# ---- the end
	await _load(4, bank | 1)
	game.level.latched[1] = true
	game.third_person = false
	_hold = {0: [Vector2(33.9, 14.4), 0.0], 1: [Vector2(35.95, 13.95), PI + 0.15], 2: [Vector2(35.75, 14.7), PI], 3: [Vector2(35.8, 15.45), PI - 0.2]}
	await _roll(60, true, func(i): _look(-0.27, -0.06))
	_card = 2
	await _take("end", 290, true, func(i): _look(-0.27 + i * 0.0003, -0.06))


func _load(n: int, sd: int) -> void:
	_cap = ""
	_hold = {}
	game.set_players(n)
	game.run_cmd("level", Rush.JOB | (sd << 8))
	await _wait(50)
	for p in game.players:
		game.rush_picks[p] = "thief"
	game.rush_pick = "thief"
	game.start_turn()
	game.freeze_ticks = 0
	game.fx_turn_start = -10.0
	for g in game.level.guards:
		g["sleep_t"] = 1 << 20
		g["pos"] = _corner()
		g["prev"] = g["pos"]
	for a in game.lives:
		a.ice = 0


## Where the guards who are not in the scene sleep: the loot furthest from the van.
func _corner() -> Vector2:
	var best := Vector2.ZERO
	var from: Vector2 = game.lives[0].position
	for it in game.level.items:
		if best == Vector2.ZERO or (it["pos"] as Vector2).distance_to(from) > best.distance_to(from):
			best = it["pos"]
	return best


func _look(yaw: float, pitch: float) -> void:
	for v in game.views:
		v.yaw = yaw
		v.pitch = pitch


func _guard(i: int, at: Vector2, dir: Vector2) -> void:
	var g: Dictionary = game.level.guards[i]
	g["prev"] = g["pos"]
	g["pos"] = at * 32.0
	g["dir"] = dir
	g["sleep_t"] = 0
	g["rest"] = 9


func _bot() -> void:
	var a: Actor = game.lives[0]
	var f: int = Bot.bot(game, game.level, a)
	for v in game.views:
		v.yaw = lerp_angle(v.yaw, Actor.q_to_yaw(f & 1023), 0.1)
		v.pitch = -0.12
	game.sim_tick([f])


## `n` frames of a scene; `clean`: the picture without the HUD; `press`: a button on its first frame.
func _roll(n: int, clean: bool, fn: Callable, botted := false, press := 0) -> void:
	for i in n:
		await process_frame
		_pic.visible = clean
		if clean:
			_pic.texture = game.local_view().cam.get_viewport().get_texture()
		_cap_f += 1
		_ink.queue_redraw()
		if botted:
			_bot()
			continue
		fn.call(i)
		for k in _hold:
			var a: Actor = game.lives[k]
			a.prev_position = a.position
			a.position = _hold[k][0] * 32.0
			a.facing = Vector2.from_angle(_hold[k][1])
			a.safe = 0
		var me: Actor = game.local_view().actor
		var yaw: float = game.local_view().yaw
		game.sim_tick(game.lives.map(func(a):
			var f := Actor.encode(0, 0, Actor.yaw_to_q(yaw if a == me else a.facing.angle()), false, press == 1 << 30 and i == 0 and a == me, false)
			return f | (press if press != 1 << 30 and i == 0 and a == me else 0)))


func _take(name: String, n: int, clean: bool, fn: Callable, botted := false, press := 0) -> void:
	_cap_f = 0 if name != "grab" and name != "shove2" else 99
	_from = Engine.get_process_frames()
	await _roll(n, clean, fn, botted, press)
	_cuts.append([name, _from, Engine.get_process_frames()])


func _paint() -> void:
	var s := _ink.size
	var k := Ui.ease_out(clampf(_cap_f / 16.0, 0.0, 1.0))
	if _card > 0:
		Ui.scrim(_ink, Rect2(Vector2.ZERO, s), 0.35 if _card == 1 else 0.5)
		Ui.display_c(_ink, Vector2(s.x / 2, s.y * (0.25 if _card == 1 else 0.22)), "TAKE IT BACK", int(s.y * 0.17), Color(Gfx.TEXT, k))
		Ui.display_c(_ink, Vector2(s.x / 2, s.y * (0.35 if _card == 1 else 0.32)), "Raccoons, loot, and 4 seconds to take back" if _card == 1 else "Play free in your browser", int(s.y * 0.05), Color(Gfx.GOLD, k))
		if _card == 2:
			Ui.display_c(_ink, Vector2(s.x / 2, s.y * 0.40), "yhang777.github.io/TakeItBack", int(s.y * 0.04), Color(Gfx.TEXT, k))
			Ui.display_c(_ink, Vector2(s.x / 2, s.y * 0.92), "Alone, with friends, or against them", int(s.y * 0.034), Color(Gfx.TEXT_DIM.lightened(0.3), k))
	elif _cap != "":
		var px := int(s.y * 0.075)
		var w := Gfx.text_w(Gfx.heading(), _cap, px)
		var p := Vector2(s.x * 0.04 - (1.0 - k) * 30.0, s.y * 0.69)
		Ui.rrect(_ink, Rect2(p.x - 14, p.y - px * 1.0, w + 32, px * 1.4), Color(Ui.INK_1, 0.82 * k), 12)
		_ink.draw_rect(Rect2(p.x - 14, p.y + px * 0.4 - 4, w + 32, 4), Color(Gfx.GOLD, k))
		_ink.draw_string(Gfx.heading(), p, _cap, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(Gfx.TEXT, k))
