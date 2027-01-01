extends SceneTree
## Screenshots of long player names online: the walkable lobby's crew corner (the role always
## shows) and the 2D crew lobby as a crewmate. Seats faked on one PC (nothing is sent; a
## made-up room code, no address anywhere). Needs a GPU, not headless.
## Run:  godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/playtest/names_shots.gd -- --no-save
## Writes shots/names_*.png. Never writes the save.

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
	root.get_texture().get_image().save_png("res://shots/names_%s.png" % name)
	print("shot ", name)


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
	net.active = true
	net.is_host = true
	net.local_idx = 0
	net.transport = "webrtc"
	game.online_ui.room = "K7QXD4"
	net.seat_peer = [1, 1, 1, 0, 0, 0]
	net.seat_name = ["Bartholomew Pipz", "WWWWWWWWWWWWWWWW", "Bo", "", "", ""]
	net.seat_ready = [true, true, false, false, false, false]
	game.state = game.State.LOBBY
	game.players = net.occupied()
	lr._spawn_in()
	await _wait(10)
	while game.curtain != null and game.curtain.is_up():
		await process_frame
	await _wait(60)
	await _snap("01_crew_corner", 10)
	hw.leave()
	net.is_host = false
	net.local_idx = 1
	net.seat_peer = [1, 7, 8, 0, 0, 0]
	await _snap("02_2d_lobby_client", 20)
	net.leave()
	quit()
