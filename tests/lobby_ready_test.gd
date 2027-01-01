extends "res://tests/run_tests.gd"
## The waiting lobby's ready-up (scripts/lobby_ready.gd): the pure rules (who counts as
## ready, the countdown's steps), then the host's flow on one PC with the seats faked (a
## crewmate's ready as Net.seat_ready would carry it): all ready starts the 3-2-1, an unready
## stops it, a late joiner stops it, the mat readies / unreadies, a crew copy follows the
## host's word, and the end of the countdown starts the heist. Solo, the mat just starts.
## None of it may touch the simulation before the start. Headless, never touches the save.
##   godot --headless --path . -s res://tests/lobby_ready_test.gd -- --no-save

const LR := preload("res://scripts/lobby_ready.gd")
var hw: HideoutWorld
var lr: LobbyReady


func _run_all() -> void:
	game.prog.persist = false
	game.persist_save = false
	hw = game.hideout_world
	hw.force = true
	lr = hw.lobby
	GameSettings.inst().set_value("hideout_mode", 0, false)
	print("== rules")
	_rules()
	print("== host flow")
	_host_flow()
	print("== crew copy")
	_crew_copy()
	print("== solo")
	_solo()
	print("ALL LOBBY READY TESTS PASSED" if failures == 0 else "%d LOBBY READY TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func _rules() -> void:
	_ok("nobody seated: not ready", not LR.everyone_ready([0, 0, 0, 0], [false, false, false, false], true))
	_ok("solo host on the mat: ready", LR.everyone_ready([1, 0, 0, 0], [true, false, false, false], true))
	_ok("the host's net ready (always on) doesn't count: the mat does",
		not LR.everyone_ready([1, 0, 0, 0], [true, false, false, false], false))
	_ok("a joiner not ready: not all", not LR.everyone_ready([1, 5, 0, 0], [true, false, false, false], true))
	_ok("everyone ready: all", LR.everyone_ready([1, 5, 0, 9], [true, true, false, true], true))
	_ok("a free seat's stale ready is ignored", LR.everyone_ready([1, 0, 0, 0], [true, false, true, false], true))
	var r := LR.step(-1.0, true, 0.016)
	_ok("all ready: the countdown starts at 3", r[1] == "start" and is_equal_approx(r[0], LR.COUNT), str(r))
	r = LR.step(2.0, false, 0.016)
	_ok("an unready stops it", r[1] == "cancel" and r[0] < 0.0, str(r))
	r = LR.step(-1.0, false, 0.016)
	_ok("nothing running, nobody ready: nothing", r[1] == "" and r[0] < 0.0, str(r))
	var cd := LR.COUNT
	var ev := ""
	var t := 0.0
	while ev != "go" and t < 10.0:
		var s := LR.step(cd, true, 0.05)
		cd = s[0]
		ev = s[1]
		t += 0.05
	_ok("it goes after about 3 s", ev == "go" and absf(t - LR.COUNT) < 0.11 and cd == 0.0, "%.2f s" % t)
	r = LR.step(0.0, true, 0.016)
	_ok("after go it holds (no second start)", r[1] == "" and r[0] == 0.0)
	var spots := {}
	for s in 4:
		var p := LR.spawn_spot(s)
		spots[p] = true
		_ok("spawn spot %d is free floor, off the mat" % s, HideoutStations.collide(p).distance_to(p) < 0.001
			and p.distance_to(LR.MAT) > LR.MAT_R + 0.4, str(p))
	_ok("four different spawn spots", spots.size() == 4)


func _tick(n := 1, dt := 0.1) -> void:
	for i in n:
		hw._process(dt)
		lr._process(dt)


func _host_flow() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	game.load_level(0)
	var net = game.net
	# a pretend room: we host seat A, seat B is a crewmate (peer 1: nothing is sent anywhere)
	net.active = true
	net.is_host = true
	net.local_idx = 0
	net.seat_peer = [1, 1, 0, 0, 0, 0]
	net.seat_name = ["Ace", "Bo", "", "", "", ""]
	net.seat_ready = [true, false, false, false, false, false]
	game.players = net.occupied()
	game.state = game.State.LOBBY
	lr._reset()
	var h0: int = game.world_hash()
	var tick0: int = game.tick
	hw.enter()
	_ok("the hideout opens in the lobby", hw.active)
	hw.pos = LR.spawn_spot(0)
	hw.mode = "walk"
	_tick(2)
	_ok("not ready at the spawn", not lr.my_ready() and lr.cd_left < 0.0)
	hw.pos = LR.MAT
	_tick(1)
	_ok("stepping on the mat readies you", lr.my_ready() and lr.host_ready)
	_tick(3)
	_ok("waiting for B: no countdown", lr.cd_left < 0.0 and lr.stats["starts"] == 0)
	hw.pos = LR.MAT + Vector2(LR.MAT_R + 0.05, 0)
	_tick(1)
	_ok("inside the step-off margin you stay ready", lr.my_ready())
	hw.pos = LR.MAT + Vector2(LR.MAT_R + 0.5, 0)
	_tick(1)
	_ok("stepping off unreadies you", not lr.my_ready())
	lr.toggle()
	_ok("R / the Ready pill toggles it off the mat", lr.my_ready())
	net.seat_ready[1] = true
	_tick(1)
	_ok("everyone ready: the 3-2-1 starts", lr.stats["starts"] == 1 and lr.cd_left > 2.5, "%.2f" % lr.cd_left)
	_tick(10)
	_ok("it counts down", lr.cd_left > 1.5 and lr.cd_left < 2.5, "%.2f" % lr.cd_left)
	net.seat_ready[1] = false
	_tick(1)
	_ok("B unreadies: it stops", lr.cd_left < 0.0 and lr.stats["cancels"] == 1)
	net.seat_ready[1] = true
	_tick(5)
	_ok("ready again: it starts over from 3", lr.stats["starts"] == 2 and lr.cd_left > 2.0)
	# a late joiner (C) takes a seat mid-countdown, not ready
	net.seat_peer[2] = 1
	net.seat_name[2] = "Cy"
	_tick(1)
	_ok("a late joiner stops it", lr.cd_left < 0.0 and lr.stats["cancels"] == 2)
	_ok("the corner tally counts them", lr.ready_count() == Vector2i(2, 3), str(lr.ready_count()))
	_ok("no simulation writes while waiting", game.world_hash() == h0 and game.tick == tick0 and game.state == game.State.LOBBY)
	net.seat_ready[2] = true
	game.players = net.occupied()
	_tick(1)
	_ok("C ready: it starts", lr.stats["starts"] == 3)
	var launched := false
	for i in 40:
		_tick(1)
		if lr.stats["launches"] > 0:
			launched = true
			break
	_ok("the countdown ends in the start", launched and lr.stats["launches"] == 1)
	_tick(3)
	_ok("the heist loaded and the hideout left", game.state == game.State.BRIEFING and not hw.active, game.state_name())
	_tick(1)
	_ok("out of the lobby the ready state resets", not lr.host_ready and lr.cd_left < 0.0 and not lr.launched)
	net.leave()
	game.state = game.State.TITLE


func _crew_copy() -> void:
	var net = game.net
	net.active = true
	net.is_host = false
	net.local_idx = 1
	net.seat_peer = [1, 7, 0, 0, 0, 0]
	net.seat_ready = [true, true, false, false, false, false]
	game.state = game.State.LOBBY
	lr._reset()
	lr.receive(true, 2500)
	_ok("a crew copy takes the host's ready and the countdown", lr.ready_of(0) and absf(lr.cd_left - 2.5) < 0.01)
	_tick(30)
	_ok("a crew copy holds at 1 until the host says go", lr.cd_left > 0.0 and ceili(lr.cd_left) == 1, "%.2f" % lr.cd_left)
	lr.receive(true, 0)
	_ok("the host's go shows Go!", lr.cd_left == 0.0)
	lr.receive(false, -1)
	_ok("the host's stop clears it", lr.cd_left < 0.0 and not lr.ready_of(0))
	lr.receive(true, 999999)
	_ok("a silly countdown is clamped", lr.cd_left <= LR.COUNT)
	net.leave()
	lr._reset()
	game.state = game.State.TITLE


func _solo() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	game.load_level(0)
	game.set_players(1)
	game.state = game.State.TITLE
	prog.open_hideout(-1)
	_ok("solo: the hideout opens", hw.active)
	hw.pos = LR.MAT
	hw.mode = "walk"
	_tick(1)
	_ok("solo: arriving on the mat doesn't fire", hw.active and game.state == game.State.TITLE)
	hw.pos = LR.spawn_spot(0)
	_tick(1)
	hw.pos = LR.MAT
	_tick(3)
	_ok("solo: stepping on the mat starts the heist", game.state == game.State.BRIEFING and not hw.active, game.state_name())
