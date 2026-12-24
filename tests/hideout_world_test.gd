extends "res://tests/run_tests.gd"
## The walkable hideout (scripts/hideout_world.gd): every station reachable on foot, each
## one opening the right hideout tab, unlock states on a fresh vs a late profile, the menu
## key, the street door starting a contract and leaving, the co-op packet sanitiser, and
## that none of it writes to the simulation. Headless, never touches the real save.
##   godot --headless --path . -s res://tests/hideout_world_test.gd -- --no-save

const ST := preload("res://scripts/hideout_stations.gd")
var hw: HideoutWorld


func _run_all() -> void:
	game.prog.persist = false
	game.persist_save = false
	hw = game.hideout_world
	hw.force = true
	var gs := GameSettings.inst()
	gs.set_value("hideout_mode", 0, false)
	print("== reachability")
	_reach()
	print("== enter + stations")
	_stations()
	print("== setting, sanitiser")
	gs.set_value("hideout_mode", 1, false)
	_ok("Hideout: Menu opens the classic menu", not hw.wants())
	gs.set_value("hideout_mode", 0, false)
	var bad := HideoutWorld._clean(PackedFloat32Array([7.0, NAN, 1e9, INF, -3.0]))
	_ok("packet sanitiser clamps and drops NaN / INF", bad[0] == 1.0 and bad[1] == 0.0 and bad[2] == ST.ROOM.z and bad[3] == 0.0
		and bad[4] == 0.0, str(bad))
	print("== waiting lobby: the ready mat, spawn spots, emotes")
	_lobby_bits()
	print("ALL HIDEOUT WORLD TESTS PASSED" if failures == 0 else "%d HIDEOUT WORLD TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


## Flood fill on a 10 cm grid from the spawn through free space (ST.collide leaves a free
## point where it is): every station's use point must be reached.
func _reach() -> void:
	var step := 0.1
	var free := func(p: Vector2) -> bool: return ST.collide(p).distance_to(p) < 0.001
	var start := Vector2i((ST.SPAWN / step).round())
	var seen := {start: true}
	var q: Array = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if seen.has(n) or n.x < 0 or n.y < 0 or n.x > int(ST.ROOM.x / step) or n.y > int(ST.ROOM.z / step):
				continue
			if free.call(Vector2(n) * step):
				seen[n] = true
				q.append(n)
	_ok("spawn is free", free.call(ST.SPAWN))
	for st in ST.LIST:
		var u: Vector2 = st["use"]
		_ok("%s reachable on foot" % st["id"], seen.has(Vector2i((u / step).round())) and free.call(u), str(u))
	var far := 0.0
	for st in ST.LIST:
		far = maxf(far, ST.SPAWN.distance_to(st["use"]))
	_ok("every station within a few seconds' walk (%.1f m)" % far, far / HideoutWorld.WALK < 3.5)


func _tick(n := 3, dt := 0.25) -> void:
	for i in n:
		hw._process(dt)


func _stations() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	game.load_level(0)
	game.state = game.State.TITLE
	var hash0: int = game.world_hash()
	var tick0: int = game.tick
	prog.open_hideout(-1)
	_ok("open_hideout enters the walkable hideout", hw.active and not prog.hideout.visible)
	_ok("the heist views stop rendering under it", hw.covers())
	_tick()
	# fresh profile: rank 1
	for st in ST.LIST:
		var lk := ST.locked(st, prog)
		var want: bool = st["id"] == "lab"
		_ok("fresh: %s %s" % [st["id"], "locked" if want else "lit"], lk == want)
		_ok("fresh: %s agrees with the tab menu" % st["id"], lk == (int(st["tab"]) == HideoutUi_T_LAB() and prog.rank() < Progression.LAB_RANK))
	var lab := ST.by_id("lab")
	hw.pos = lab["use"]
	_tick(1)
	_ok("standing at the lab focuses it", hw.focus.get("id", "") == "lab")
	_ok("a locked station doesn't open", not hw.use_station(hw.focus) and not prog.hideout.visible)
	# late profile: everything lit, each station opens its own tab
	prog.rep = Progression.rep_for_rank(7)
	hw.room.refresh(prog, game)
	for st in ST.LIST:
		_ok("late: %s lit" % st["id"], not ST.locked(st, prog) and hw.room.stations[st["id"]]["lit"])
		if int(st["tab"]) == ST.EXIT:
			continue
		hw.pos = st["use"]
		hw.mode = "walk"
		_tick(1)
		_ok("%s focused at its use point" % st["id"], hw.focus.get("id", "") == st["id"])
		hw.use_station(hw.focus)
		_ok("%s eases the camera in" % st["id"], hw.mode == "ease_in")
		_tick(3)
		_ok("%s opens tab %d" % [st["id"], st["tab"]], prog.hideout.visible and prog.hideout.tab == int(st["tab"]),
			"tab %d visible %s" % [prog.hideout.tab, prog.hideout.visible])
		prog.hideout.close()
		_tick(1)
		_ok("%s: closing returns to walking" % st["id"], hw.mode == "ease_out" and hw.active)
		_tick(3)
	# the menu key
	hw.open_menu(HideoutUi_T_FENCE(), false)
	_ok("the menu key opens the classic menu at once", prog.hideout.visible and prog.hideout.tab == HideoutUi_T_FENCE())
	prog.hideout.close()
	_tick(3)
	_ok("no simulation writes while walking", game.world_hash() == hash0 and game.tick == tick0 and game.recordings.is_empty()
		and game.state == game.State.TITLE)
	# Esc-style leave, then the street door
	var spot := hw.pos
	hw.leave()
	_ok("leave hands the screen back", not hw.active and game.state == game.State.TITLE)
	prog.open_hideout(-1)
	_ok("the same spot on return", hw.active and hw.pos == spot)
	hw.pos = ST.by_id("exit")["use"]
	hw.mode = "walk"
	_tick(1)
	_ok("the door is focused", hw.focus.get("id", "") == "exit")
	_ok("the door starts the contract", hw.use_station(hw.focus))
	_tick(2)
	_ok("the heist loaded and the hideout left", not hw.active and game.state == game.State.BRIEFING, game.state_name())


## The ready mat (scripts/lobby_ready.gd) sits on free, reachable floor clear of the door's
## use ring and the spawn row; the presence packet carries the emote tag (sanitised); a
## hideout emote bumps the tag and a crewmate's new tag plays on their egg.
func _lobby_bits() -> void:
	var LR := preload("res://scripts/lobby_ready.gd")
	var free := func(p: Vector2) -> bool: return ST.collide(p).distance_to(p) < 0.001
	var ok := true
	for i in 16:
		var p: Vector2 = LR.MAT + Vector2.from_angle(TAU * i / 16.0) * (LR.MAT_R - 0.3)
		ok = ok and free.call(p)
	_ok("the ready mat is open floor", ok and free.call(LR.MAT))
	_ok("the mat is off the door's use ring", LR.MAT.distance_to(ST.by_id("exit")["use"]) > ST.USE_RANGE + LR.MAT_R * 0.5)
	_ok("no station's use point is on the mat", ST.nearest(LR.MAT).is_empty())
	_ok("the mat is a short walk from the spawn", ST.SPAWN.distance_to(LR.MAT) / HideoutWorld.WALK < 1.5)
	var q := HideoutWorld._clean(PackedFloat32Array([1, 8, 8, 0, 0, 1e9]))
	_ok("packet: the emote tag is clamped", q.size() == HideoutWorld.NET_SIZE and q[5] == 8000.0, str(q))
	q = HideoutWorld._clean(PackedFloat32Array([1, 8, 8, 0, 0, -5]))
	_ok("packet: a negative tag is 0", q[5] == 0.0)
	var t0 := hw.emote_tag
	hw.play_emote(3)
	_ok("an emote bumps the tag (kind in the low 3 bits)", hw.emote_tag != t0 and hw.emote_tag % 8 == 3 and hw.emote_tag > 0)
	hw.play_emote(99)
	_ok("an unknown emote is ignored", hw.emote_tag % 8 == 3)
	_ok("the hideout packet carries it", hw._my_packet()[5] == float(hw.emote_tag))
	var lr: LobbyReady = hw.lobby
	_ok("the wheel: up is the first emote, right the third", _pick(lr, Vector2(0, -80)) == 0 and _pick(lr, Vector2(80, 0)) == 2
		and _pick(lr, Vector2(3, 3)) == -1)


func _pick(lr: LobbyReady, aim: Vector2) -> int:
	lr._aim = aim
	return lr.wheel_choice()


func HideoutUi_T_LAB() -> int:
	return preload("res://scripts/hideout_ui.gd").T_LAB


func HideoutUi_T_FENCE() -> int:
	return preload("res://scripts/hideout_ui.gd").T_FENCE
