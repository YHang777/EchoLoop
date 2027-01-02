extends SceneTree
## Screenshots of the direct IP screens: title hint, host lobby (invite card states), join
## screen and the "How to play online" guide. UPnP never runs here (bot_driven): the
## router answers are faked with documentation addresses (203.0.113.x).
## Run:  godot --path . --resolution 1280x720 --script res://tests/online_shots.gd -- --no-save
## Writes shots/online_*.png.

var game


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_shots.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _snap(name: String, frames := 20) -> void:
	await _wait(frames)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_png("res://shots/online_%s.png" % name)
	print("shot ", name, " ", root.get_texture().get_size())


func _shots() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait(10)
	game.state = game.State.TITLE
	game.menu_sel = 2
	await _snap("title", 40)
	game._host()
	await _wait(5)
	var o: OnlineHelp = game.online
	o.upnp_state = "ready"
	o.public_ip = "203.0.113.7"
	await _snap("host_ready", 30)
	o.hide_public = true
	o._say("Internet address copied")
	await _snap("host_hidden")
	o.hide_public = false
	o.public_ip = ""
	o.upnp_state = "cgnat"
	await _snap("host_cgnat")
	o.upnp_state = "checking"
	await _snap("host_checking")
	o.upnp_state = "ready"
	o.public_ip = "203.0.113.7"
	o.net_state = "done"
	o.net_verdict = NetCheck.verdict({"mapped": true, "method": "natpmp", "router_ext": "203.0.113.7", "stun_ip": "203.0.113.7"})
	await _snap("host_verdict_join")
	o.net_verdict = NetCheck.verdict({"mapped": true, "method": "pcp", "stun_ip": "203.0.113.7"})
	await _snap("host_verdict_probably")
	o.upnp_state = "manual"
	o.public_ip = ""
	o.net_verdict = NetCheck.verdict({"mapped": false, "stun_ip": "203.0.113.7"})
	await _snap("host_verdict_blocked")
	o.net_state = "idle"
	o.net_verdict = {}
	o._open_help(0)
	await _snap("help_lan")
	for i in [1, 2, 3, 4]:
		o.help_sel = i
		await _snap("help_%d" % i, 10)
	o.help_open = false
	game.net.leave()
	game.typing_ip = true
	game.join_ip = "192.168.1.20"
	game.lobby_msg = ""
	game.state = game.State.LOBBY
	await _snap("join", 30)
	game.lobby_msg = "That port number isn't valid. It should be 1 to 65535 (Take It Back uses 24680)."
	await _snap("join_error")
	quit()
