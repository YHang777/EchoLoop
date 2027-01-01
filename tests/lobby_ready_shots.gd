extends SceneTree
## Screenshots of the walkable waiting lobby (scripts/lobby_ready.gd): the spawn-in hop and
## puff, the crew on the ready mat with their ticks and the corner list, the 3-2-1 countdown,
## and the countdown over the 2D lobby. One PC with the seats faked (no connection, no
## address anywhere: the corner shows a made-up room code). Needs a GPU, not headless.
## Run:  godot --path . --resolution 1600x900 --script res://tests/lobby_ready_shots.gd -- --no-save
## Writes shots/lobby_*.png. Never writes the save.

const LR := preload("res://scripts/lobby_ready.gd")
var game
var hw: HideoutWorld
var lr: LobbyReady


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_shots.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _snap(name: String, frames := 30) -> void:
	await _wait(frames)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_png("res://shots/lobby_%s.png" % name)
	print("shot ", name)


func _look(from: Vector3, to: Vector3) -> Transform3D:
	return Transform3D(Basis(), from).looking_at(to, Vector3.UP)


func _crew(s: int, p: Vector2, yaw := PI) -> void:
	hw._net_in[s] = PackedFloat32Array([1.0, p.x, p.y, yaw, 0.0, 0.0])


func _shots() -> void:
	await _wait(5)
	var prog: Progression = game.prog
	prog.persist = false
	game.persist_save = false
	prog.reset_state()
	hw = game.hideout_world
	hw.force = true
	hw.visited = true
	lr = hw.lobby
	GameSettings.inst().set_value("hideout_mode", 0, false)
	var net = game.net
	# a pretend room code session: we host A; B and C are "here" (peer 1: nothing is sent)
	net.active = true
	net.is_host = true
	net.local_idx = 0
	net.transport = "webrtc"
	game.online_ui.room = "K7QXD4"
	net.seat_peer = [1, 0, 0, 0, 0, 0]
	net.seat_name = ["Ace", "Bo", "Cy", "", "", ""]
	net.seat_ready = [true, false, false, false, false, false]
	game.state = game.State.LOBBY
	game.players = net.occupied()
	# ---- spawn-in: you, then B pop in by the street door
	lr._spawn_in()
	await _wait(10)
	while game.curtain != null and game.curtain.is_up():
		await process_frame
	await _wait(60)
	hw.shot_cam = _look(Vector3(8.4, 1.75, 5.6), Vector3(8.4, 0.55, 8.6))
	net.seat_peer[1] = 1
	_crew(1, LR.spawn_spot(1), PI)
	lr._me_spawn = true
	await _snap("01_spawn_in", 9)
	await _wait(60)
	# ---- the crew on the mat: you and B ready, C walking up
	net.seat_peer[2] = 1
	game.players = net.occupied()
	_crew(1, LR.MAT + Vector2(0.45, 0.2), PI * 0.9)
	_crew(2, Vector2(12.2, 7.5), PI * 0.6)
	hw.pos = LR.MAT + Vector2(-0.38, 0.05)
	hw.yaw = PI
	hw.vel = Vector2.ZERO
	await _wait(10)
	net.seat_ready[1] = true
	hw.shot_cam = _look(Vector3(10.7, 2.2, 5.45), Vector3(10.9, 0.6, 8.2))
	await create_timer(0.8).timeout
	await _snap("02_mat_ready", 1)
	# ---- C wanders where their name tag lands under the crew corner panel (top left): the
	# tag hides rather than peeking through the panel
	if lr.corner_r.size.x > 0.0:
		var aim := lr.corner_r.get_center() + Vector2(10, 6)
		var best := Vector2(12.2, 7.5)
		var bd := INF
		for ix in 60:
			for iz in 60:
				var w := Vector2(4.0 + ix * 0.25, 2.0 + iz * 0.25)
				var q: Vector3 = hw._to_screen(Vector3(w.x, 1.55, w.y))
				if q.z > 0.0 and Vector2(q.x, q.y).distance_to(aim) < bd:
					bd = Vector2(q.x, q.y).distance_to(aim)
					best = w
		_crew(2, best, PI * 0.6)
		await create_timer(0.5).timeout
		await _snap("02b_tag_under_corner", 1)
		_crew(2, Vector2(12.2, 7.5), PI * 0.6)
		await _wait(10)
	# ---- C steps on: everyone ready, the countdown runs
	_crew(2, LR.MAT + Vector2(0.05, -0.45), PI)
	net.seat_ready[2] = true
	await _snap("03_countdown_3", 12)
	while lr.cd_left > 1.85:
		await process_frame
	await _snap("04_countdown_2", 1)
	net.seat_ready[2] = false            # (stop before it would start a heist)
	await _wait(10)
	# ---- over the 2D lobby: as crewmate B who stayed in the menu (no host invite card, so no
	# address on screen), the host's countdown arriving
	hw.shot_cam = null
	hw.leave()
	net.is_host = false
	net.local_idx = 1
	net.seat_peer = [1, 7, 8, 0, 0, 0]
	lr.receive(true, 2400)
	await _snap("05_countdown_2d_lobby", 4)
	lr.receive(false, -1)
	print("lobby shots done (countdown cancels: %d)" % lr.stats["cancels"])
	net.leave()
	quit()
