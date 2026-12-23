extends SceneTree
## Two real processes on localhost: a host and a client, both in the walkable hideout.
## The client walks a loop round the Print Shop; the host must see that crewmate egg
## arrive (in the hideout) and follow it. Presentation-only traffic: the lockstep sim
## (world_hash) must not change on either side.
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
	var tl := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tl < 5000 and game.net.seat_count() > 1:
		await process_frame     # stay up until the client has finished its walk
	_out(path > 3.0 and span.size.x > 1.0 and span.size.y > 1.0 and hash_ok and has_node,
		"crewmate walked %.1f m in the host's hideout, sim untouched %s" % [path, hash_ok])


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
	_out(game.world_hash() == h0 and stayed, "walked for 8 s in the hideout (stayed %s, sim untouched %s)" % [stayed, game.world_hash() == h0])


func ST_collide(p: Vector2) -> Vector2:
	return preload("res://scripts/hideout_stations.gd").collide(p)
