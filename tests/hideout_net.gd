extends SceneTree
## Two real processes on localhost: a host and a client, both in the walkable hideout.
## The client walks a loop round the Print Shop; the host must see that crewmate egg
## arrive (in the hideout) and follow it. Then the client readies up as a phone would (Touch
## on): the 2D lobby's footer "Ready" tapped, the hideout's Ready pill tapped (unready), and
## walking onto the ready mat with the on-screen stick (ready); the host must see each.
## Presentation-only traffic: the lockstep sim (world_hash) must not change on either side.
##   powershell -ExecutionPolicy Bypass -File tests\hideout_net.ps1
## or by hand:
##   godot --headless --path . --script res://tests/hideout_net.gd -- host --no-save --port=N
##   godot --headless --path . --script res://tests/hideout_net.gd -- join --no-save --port=N

var game
var hw: HideoutWorld
var role := "host"
var port := 24681


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = int(a.substr(7))
		elif a == "host" or a == "join":
			role = a
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_main.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _out(ok: bool, msg: String) -> void:
	print("HWNET %s %s %s" % [role, "PASS" if ok else "FAIL", msg])
	quit(0 if ok else 1)


func _main() -> void:
	await _frames(5)
	hw = game.hideout_world
	hw.force = true
	game.state = game.State.TITLE
	var err: String = await (game.net.host(port) if role == "host" else game.net.join("127.0.0.1", port))
	if err != "":
		_out(false, "connect: " + err)
		return
	var t0 := Time.get_ticks_msec()
	if role == "host":
		game.state = game.State.LOBBY
		while game.net.seat_count() < 2 and Time.get_ticks_msec() - t0 < 30000:
			await process_frame
		if game.net.seat_count() < 2:
			_out(false, "nobody joined")
			return
	else:
		while not game.net.active and Time.get_ticks_msec() - t0 < 30000:
			await process_frame
		if not game.net.active:
			_out(false, "no connection")
			return
	await _frames(30)     # the lobby settles (seat assignment, state sync)
	var h0: int = game.world_hash()
	hw.enter()
	await _frames(5)
	if not hw.active:
		_out(false, "could not enter the hideout")
		return
	if role == "host":
		await _host_watch(h0)
	else:
		await _client_walk(h0)


## Host: wait for seat 1 to show up in the hideout, then follow it moving.
func _host_watch(h0: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000 and not (hw.peers.has(1) and hw.peers[1].get("in", false)):
		await process_frame
	if not (hw.peers.has(1) and hw.peers[1].get("in", false)):
		_out(false, "the client never appeared in the hideout (peers %s)" % [hw.peers.keys()])
		return
	print("HWNET host sees seat 1 in the hideout at ", hw.peers[1]["pos"])
	var seen: Array = []
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 6000:
		await _frames(6)
		if hw.peers.has(1):
			seen.append(Vector2(hw.peers[1]["pos"]))
	var path := 0.0
	var span := Rect2(seen[0], Vector2.ZERO) if not seen.is_empty() else Rect2()
	for i in range(1, seen.size()):
		path += (seen[i] as Vector2).distance_to(seen[i - 1])
		span = span.expand(seen[i])
	var has_node: bool = hw.peers.has(1) and not (hw.peers[1].get("fig", {}) as Dictionary).is_empty()
	print("HWNET host followed %d samples, path %.2f m, box %s" % [seen.size(), path, span.size])
	var hash_ok: bool = game.world_hash() == h0
	# the client's touch ready-ups: ready (2D lobby footer), not ready (pill), ready (the mat)
	var seen_r: Array = [bool(game.net.seat_ready[1])]
	var tr := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tr < 40000 and game.net.seat_count() > 1 and int(game.net.seat_peer[1]) > 0:   # (gone: its seat may be held, net.gd)
		var r := bool(game.net.seat_ready[1])
		if r != seen_r[-1]:
			seen_r.append(r)
			print("HWNET host sees seat 1 ready ", r)
		await process_frame     # stay up until the client has finished
	var ready_ok: bool = seen_r.slice(-3) == [true, false, true]
	_out(path > 3.0 and span.size.x > 1.0 and span.size.y > 1.0 and hash_ok and has_node and ready_ok,
		"crewmate walked %.1f m in the host's hideout, sim untouched %s, touch ready-ups seen %s" % [path, hash_ok, seen_r])


## Client: walk a rectangle in the open floor for 8 s (moves the real walker state).
func _client_walk(h0: int) -> void:
	var pts := [Vector2(5.0, 8.0), Vector2(11.0, 8.0), Vector2(11.0, 4.0), Vector2(5.0, 4.0)]
	var t0 := Time.get_ticks_msec()
	var i := 0
	var stayed := true
	while Time.get_ticks_msec() - t0 < 8000:
		stayed = stayed and hw.active
		var to: Vector2 = pts[i % pts.size()]
		if hw.pos.distance_to(to) < 0.3:
			i += 1
		var dir: Vector2 = (to - hw.pos).normalized()
		hw.pos = ST_collide(hw.pos + dir * 3.4 * (1.0 / 60.0))
		hw.yaw = atan2(-dir.x, -dir.y)
		hw.vel = dir * 3.4
		await process_frame
	var why: String = await _client_touch_ready()
	_out(game.world_hash() == h0 and stayed and why == "", "walked for 8 s in the hideout (stayed %s, sim untouched %s), touch ready: %s" % [
		stayed, game.world_hash() == h0, "ok" if why == "" else why])


## Client, as a phone (Touch on): ready from the 2D lobby's footer, unready with the hideout's
## Ready pill, ready again by walking onto the mat with the on-screen stick. "" = all worked.
func _client_touch_ready() -> String:
	var was := Touch.on
	Touch.on = true
	var net = game.net
	var lr: LobbyReady = hw.lobby
	# (the walk above crossed the mat and readied; stepping out of the hideout unreadies)
	hw.leave()
	await _until(func(): return not bool(net.seat_ready[net.local_idx]))
	await _until(func(): return false, 600)
	# 1. the 2D lobby (a phone set to the Menu hideout, or one that stepped out): tap its footer's Ready
	var hud = game.hud
	hud.queue_redraw()
	await _frames(3)
	var ready_r := Rect2()
	for h in hud._mhits.get("lobby_keys", []):
		if String(h[1]) == "ENTER":
			ready_r = h[0]
	if ready_r.size == Vector2.ZERO:
		Touch.on = was
		return "no Ready in the 2D lobby's footer (%s)" % [hud._mhits.get("lobby_keys", [])]
	var at: Vector2 = hud.get_global_transform_with_canvas() * ready_r.get_center()
	for down in [true, false]:
		var m := InputEventMouseButton.new()       # (the mouse copy the engine makes of the tap)
		m.button_index = MOUSE_BUTTON_LEFT
		m.pressed = down
		m.device = InputEvent.DEVICE_ID_EMULATION
		m.position = at
		hud._input(m)
		await _frames(2)
	await _until(func(): return bool(net.seat_ready[net.local_idx]))
	if not bool(net.seat_ready[net.local_idx]):
		Touch.on = was
		return "the footer's Ready tap didn't ready (state %s, at %s, keys %s, level %s, blocking %s, mouse %d)" % [game.state_name(), at,
			hud._mhits.get("lobby_keys", []), game.level != null, game.prog.ui_blocking(), Input.mouse_mode]
	# 2. back in the walkable hideout: the Ready pill (top right under touch) unreadies
	hw.pos = Vector2(5.0, 8.0)
	hw.enter()
	await _frames(10)
	var tc := TouchControls.new()
	tc.game = game
	game.add_child(tc)
	await _frames(3)
	if lr._pill.size.x <= 0.0:
		tc.queue_free()
		Touch.on = was
		return "no Ready pill in the walkable hideout"
	var pat: Vector2 = lr._ui.get_global_transform_with_canvas() * lr._pill.get_center()
	for down in [true, false]:
		var t := InputEventScreenTouch.new()
		t.index = 0
		t.pressed = down
		t.position = pat
		lr._unhandled_input(t)
		await _frames(2)
	await _until(func(): return not bool(net.seat_ready[net.local_idx]))
	if bool(net.seat_ready[net.local_idx]):
		tc.queue_free()
		Touch.on = was
		return "the Ready pill tap didn't unready"
	# 3. walk onto the mat with the on-screen stick: facing it, the thumb pushed up
	var d: Vector2 = LobbyReady.MAT - hw.pos
	hw.yaw = atan2(-d.x, -d.y)
	var st: Array = TouchLayout.stick(Vector2(tc._W(), tc._H()), tc._opts(), Touch.insets())
	var home: Vector2 = tc.get_global_transform_with_canvas() * Vector2(st[0])
	var t0 := InputEventScreenTouch.new()
	t0.index = 1
	t0.pressed = true
	t0.position = home
	tc._input(t0)
	var tw := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tw < 6000 and not lr.on_mat:
		var dg := InputEventScreenDrag.new()
		dg.index = 1
		dg.position = home + Vector2(0, -60)
		tc._input(dg)
		var dd: Vector2 = LobbyReady.MAT - hw.pos
		hw.yaw = atan2(-dd.x, -dd.y)       # (keeps facing it: the look finger's job on a phone)
		await process_frame
	var t1 := InputEventScreenTouch.new()
	t1.index = 1
	t1.pressed = false
	t1.position = home + Vector2(0, -60)
	tc._input(t1)
	await _until(func(): return bool(net.seat_ready[net.local_idx]))
	var ok: bool = lr.on_mat and bool(net.seat_ready[net.local_idx])
	var msg := "" if ok else "the stick walk didn't reach the mat / ready (on mat %s, at %s)" % [lr.on_mat, hw.pos]
	await _until(func(): return false, 1500)      # (the host reads the last ready before we go)
	tc.queue_free()
	Touch.on = was
	return msg


## Waits (real time, up to ms) for the seat state to come back from the host.
func _until(f: Callable, ms := 3000) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms and not f.call():
		await process_frame


func ST_collide(p: Vector2) -> Vector2:
	return preload("res://scripts/hideout_stations.gd").collide(p)
