extends "res://tests/run_tests.gd"
## Find a crew (quick play) and the reconnect / drop-in plumbing, headless, no network service:
## - QuickPlay.pick(): skips full rooms, rooms mid-heist, other versions and (in the browser)
##   full-game hosts; fuller crews first; at most MAX_TRIES.
## - The Play online flow with a fake room transport (the same interface as
##   scripts/webrtc_transport.gd / eos_transport.gd), driven with real input (root.push_input):
##   joins the best open room (after one that filled up meanwhile), or opens a PUBLIC room and
##   waits ("Waiting for crew… 1/6 · Start solo anytime"); a search that never answers gives up
##   after SEARCH_S and opens a room; Host a room stays private until Public is flipped; a room
##   mid-heist is hidden from the list.
## - RejoinNote (a restarted game's way back into its seat) and Net's seat hold / banner.
## Run:  godot --headless --path . --script res://tests/quick_play_test.gd -- --no-save --no-eos


class FakeRooms:
	extends Node
	signal status(text: String)
	var rooms: Array = []           # what list_public returns
	var hang := false               # list_public never answers
	var full_codes: Array = []      # join_room refuses these ("full")
	var joins: Array = []
	var hosted := 0
	var pub: Array = []             # every set_public(on, open)
	var failed_reason := ""
	var port := 0

	func list_public(_n := "") -> Dictionary:
		await get_tree().process_frame
		if hang:
			await get_tree().create_timer(60.0).timeout
		return {"err": "", "rooms": rooms.duplicate(true)}

	func join_room(code: String, _n := "") -> Dictionary:
		await get_tree().process_frame
		joins.append(code)
		if code in full_codes:
			return {"err": "That room is full (4 players)."}
		var p := ENetMultiplayerPeer.new()
		p.create_client("127.0.0.1", port)       # (nobody listens: it just stays "connecting")
		return {"err": "", "peer": p}

	func host_room(_n := "") -> Dictionary:
		await get_tree().process_frame
		hosted += 1
		var p := ENetMultiplayerPeer.new()
		var e := p.create_server(port, 3)
		if e != OK:
			return {"err": "Couldn't host (%s)" % error_string(e)}
		return {"err": "", "code": "K7QXD4", "peer": p}

	func set_public(on: bool, open: bool) -> void:
		pub.append([on, open])

	func close_room() -> void:
		pass


var fake: FakeRooms


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _key(kc: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.pressed = down
		e.physical_keycode = kc
		e.keycode = kc
		root.push_input(e, true)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(cond: Callable, secs := 10.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < secs * 1000.0:
		await process_frame
	return cond.call()


func _run() -> void:
	await _frames(3)
	_pick_rules()
	await _flow()
	_rejoin_note()
	_hold_rules()
	print("QUICK PLAY TEST %s (%d failed)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)


func _pick_rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rooms := [
		{"code": "AAAAAA", "n": 6, "open": true, "proto": Net.PROTOCOL},        # full
		{"code": "BBBBBB", "n": 2, "open": false, "proto": Net.PROTOCOL},       # mid-heist
		{"code": "CCCCCC", "n": 1, "open": true, "proto": Net.PROTOCOL - 1},    # another version
		{"code": "DDDDDD", "n": 1, "open": true, "proto": Net.PROTOCOL},
		{"code": "EEEEEE", "n": 3, "open": true, "proto": Net.PROTOCOL},
		{"code": "FFFFFF", "n": 2, "m": "full"},                                 # a full-game desktop host
		{"code": "bad", "n": 1},
		{"code": "GGGGGG", "n": 0},
	]
	var got := QuickPlay.pick(rooms, Net.PROTOCOL, false, [], rng)
	_ok("pick: skips full, mid-heist, other-version and broken rooms; fuller crews first", got == ["EEEEEE", "FFFFFF", "DDDDDD"], str(got))
	var web := QuickPlay.pick(rooms, Net.PROTOCOL, true, [], rng)
	_ok("pick (browser): never a full-game host's room", web == ["EEEEEE", "DDDDDD"], str(web))
	_ok("pick: tried rooms are left out", QuickPlay.pick(rooms, Net.PROTOCOL, false, ["EEEEEE"], rng) == ["FFFFFF", "DDDDDD"])
	var many: Array = []
	for i in 10:
		many.append({"code": "H%05d" % i, "n": 1})
	_ok("pick: at most MAX_TRIES rooms", QuickPlay.pick(many, Net.PROTOCOL, false).size() == QuickPlay.MAX_TRIES)
	_ok("pick: none open -> empty (open our own)", QuickPlay.pick([rooms[0], rooms[1]], Net.PROTOCOL, false).is_empty())
	_ok("waiting line: 1/6, start solo anytime", QuickPlay.waiting_line(1) == "Waiting for crew… 1/6  ·  Start solo anytime")
	_ok("waiting line with company", QuickPlay.waiting_line(3).begins_with("3/6 in the crew"))


func _flow() -> void:
	var ui = game.online_ui
	GameSettings.inst().player_name = "Pip"
	game.net.my_name = "Pip"
	fake = FakeRooms.new()
	fake.port = 29500 + randi() % 900
	ui.add_child(fake)
	ui.transport_override = fake
	# 1. an open room exists (the fullest one filled up meanwhile): join the next best
	fake.rooms = [{"code": "AAAAAA", "n": 3}, {"code": "BBBBBB", "n": 1}, {"code": "CCCCCC", "n": 6}]
	fake.full_codes = ["AAAAAA"]
	game._open_online()
	await _frames(2)
	_ok("Play online: Find a crew is the first card and has the focus", str(ui._items()[0][0]) == "Find a crew" and ui.sel == 0)
	_key(KEY_ENTER)
	await _frames(1)
	_ok("Enter on Find a crew: the search page", ui.page == ui.Page.QUICK and ui.busy)
	ui.queue_redraw()
	await _frames(1)
	var ok := await _until(func() -> bool: return not ui.visible)
	_ok("joins the best open room after one that filled up (AAAAAA full -> BBBBBB)", ok and fake.joins == ["AAAAAA", "BBBBBB"], str(fake.joins))
	_ok("...into the crew lobby, connecting, with a reconnect path set", game.state == game.State.LOBBY
		and game.lobby_msg.begins_with("Connecting to room BBB-BBB") and game.net.rejoin_cb.is_valid() and game.net.transport == "webrtc")
	game.net.leave()
	game.state = game.State.TITLE
	# 2. no open room: a public room of our own, waiting
	fake.rooms = [{"code": "AAAAAA", "n": 6}, {"code": "BBBBBB", "n": 2, "open": false}]
	fake.joins.clear()
	game._open_online()
	await _frames(2)
	_key(KEY_ENTER)
	ok = await _until(func() -> bool: return ui.page == ui.Page.HOST and ui.room != "")
	_ok("nobody waiting: opens a public room of its own", ok and fake.joins.is_empty() and fake.hosted == 1 and ui.quick and ui.public_room)
	_ok("...listed as public and open (in the lobby, 1 of 4)", fake.pub.size() > 0 and fake.pub[-1] == [true, true], str(fake.pub))
	var items: Array = ui._items()
	_ok("...Go to the lobby / Copy room code (invite a friend) / Public: On", str(items[0][0]) == "Go to the lobby" and str(items[1][0]) == "Copy room code"
		and str(items[2][0]) == "Public room: On", str(items))
	await _frames(2)
	_ok("...the lobby says: Waiting for crew… 1/6 · Start solo anytime", game.lobby_msg == QuickPlay.waiting_line(1), game.lobby_msg)
	_shot("quick_host")
	# Public off with the keys (S S Enter), then on again
	_key(KEY_S)
	_key(KEY_S)
	_key(KEY_ENTER)
	await _frames(2)
	_ok("Public row: Off with the keys -> unlisted", not ui.public_room and fake.pub[-1] == [false, false], str(fake.pub))
	_key(KEY_ENTER)
	await _frames(2)
	_ok("...and On again", ui.public_room and fake.pub[-1] == [true, true])
	# mid-heist: hidden from the list (a friend with the code can still drop in)
	game.state = game.State.PLAYING
	await _frames(2)
	_ok("a room mid-heist is hidden from Find a crew", fake.pub[-1] == [true, false], str(fake.pub[-1]))
	game.state = game.State.LOBBY
	await _frames(2)
	_ok("...back in the lobby: listed again", fake.pub[-1] == [true, true])
	_key(KEY_W)
	_key(KEY_W)
	_key(KEY_ENTER)
	await _frames(2)
	_ok("Go to the lobby: the page closes onto the crew lobby", not ui.visible and game.state == game.State.LOBBY and game.net.is_host)
	game.net.leave()
	game.state = game.State.TITLE
	# 3. Host a room: private until the host flips Public
	fake.pub.clear()
	game._open_online()
	await _frames(2)
	_key(KEY_S)
	_key(KEY_ENTER)
	ok = await _until(func() -> bool: return ui.page == ui.Page.HOST and ui.room != "")
	_ok("Host a room stays private", ok and not ui.quick and not ui.public_room and fake.pub[-1] == [false, false], str(fake.pub))
	_ok("...its rows: Open the crew lobby / Copy room code / Public room: Off", str(ui._items()[0][0]) == "Open the crew lobby"
		and str(ui._items()[2][0]) == "Public room: Off")
	_shot("host_private")
	game.net.leave()
	ui.close()
	game.state = game.State.TITLE
	# 4. a search that never answers: after SEARCH_S it opens a room instead of hanging
	fake.hang = true
	fake.hosted = 0
	game._open_online()
	await _frames(2)
	_key(KEY_ENTER)
	await _frames(3)
	_shot("quick_search")
	var t0 := Time.get_ticks_msec()
	ok = await _until(func() -> bool: return ui.page == ui.Page.HOST and ui.room != "", QuickPlay.SEARCH_S + 4.0)
	_ok("a silent room service: gives up after %d s and opens a public room" % int(QuickPlay.SEARCH_S),
		ok and fake.hosted == 1 and Time.get_ticks_msec() - t0 >= int(QuickPlay.SEARCH_S * 1000.0) - 300)
	game.net.leave()
	ui.close()
	game.state = game.State.TITLE
	fake.hang = false
	# 5. Esc while searching goes back to the menu
	game._open_online()
	await _frames(2)
	fake.rooms = []
	_key(KEY_ENTER)
	await _frames(1)
	_ok("the search page has no dead keys while it works", ui.busy and ui._items().is_empty())
	ui.transport_override = null
	ui.close()
	game.state = game.State.TITLE
	await _frames(30)
	game.net.leave()


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var img := root.get_texture().get_image()
	img.save_png("res://build/quick_play_%s.png" % name)


func _rejoin_note() -> void:
	var was := RejoinNote.enabled
	RejoinNote.enabled = true
	RejoinNote.path = OS.get_cache_dir().path_join("echoloop_rejoin_test.cfg")
	RejoinNote.write("webrtc", "K7QXD4", 123456789, 2)
	var n := RejoinNote.read()
	_ok("RejoinNote: a fresh note reads back", n.get("kind") == "webrtc" and n.get("target") == "K7QXD4" and n.get("key") == 123456789 and n.get("seat") == 2)
	var cf := ConfigFile.new()
	cf.load(RejoinNote.path)
	cf.set_value("rejoin", "t", int(Time.get_unix_time_from_system()) - RejoinNote.FRESH_S - 5)
	cf.save(RejoinNote.path)
	_ok("RejoinNote: an old note (the seat's hold is over) is ignored", RejoinNote.read().is_empty())
	RejoinNote.write("eos", "K7QXD4", 0, 1)
	_ok("RejoinNote: no key, no note", RejoinNote.read().is_empty())
	RejoinNote.write("enet", "203.0.113.20:24680", 5, 1)
	RejoinNote.clear()
	_ok("RejoinNote: a clean leave removes it", not FileAccess.file_exists(RejoinNote.path))
	RejoinNote.enabled = false
	RejoinNote.write("enet", "203.0.113.20:24680", 5, 1)
	_ok("RejoinNote: never written in tests / --no-save", not FileAccess.file_exists(RejoinNote.path))
	RejoinNote.enabled = was
	RejoinNote.path = RejoinNote.PATH


func _hold_rules() -> void:
	var net = game.net
	_ok("protocol 13: rejoin keys, watch and resume RPCs", Net.PROTOCOL >= 13)
	_ok("rejoin keys are never 0", Net.new_key() != 0 and Net.new_key() != Net.new_key())
	# the log a newcomer catches up from: packed, unpacked, refused when broken
	net._loop_log = [PackedInt32Array([1, 2, 3]), PackedInt32Array([4, 5, 6])]
	var z: PackedByteArray = net._pack_log()
	var back = Net.unpack_log(z, 3)
	_ok("watch log: packs and unpacks exactly", back is PackedInt32Array and back == PackedInt32Array([1, 2, 3, 4, 5, 6]))
	_ok("watch log: a lane count that doesn't fit is refused", Net.unpack_log(z, 4) == null and Net.unpack_log(PackedByteArray([1, 2]), 3) == null)
	net._loop_log.clear()
	# a held seat: named, counted, not blocking the start, banner with a countdown
	net.active = true
	net.is_host = true
	net.seat_peer = [1, -1, 0, 0, 0, 0]
	net.seat_name = ["Host", "Mochi", "", "", "", ""]
	net.seat_ready = [true, false, false, false, false, false]
	net.hold_until = [0, Time.get_ticks_msec() + 27000, 0, 0]
	_ok("a held seat keeps its name and its place in the crew", net.name_of(1) == "Mochi" and net.occupied() == ["A", "B"] and net.held_count() == 1)
	_ok("...doesn't hold up the start (all ready)", net.all_ready())
	_ok("...and everyone sees: Mochi lost connection · Waiting 27 s", net.hold_banner() == "Mochi lost connection  ·  Waiting 27 s", net.hold_banner())
	_ok("the walkable lobby's ready check skips it too", LobbyReady.everyone_ready(net.seat_peer, net.seat_ready, true))
	net.hold_until[1] = Time.get_ticks_msec() - 1
	net._expire_holds()
	_ok("after the hold the seat is freed as before", net.seat_peer[1] == 0 and net.name_of(1) == "" and net.held_count() == 0)
	net.leave()
