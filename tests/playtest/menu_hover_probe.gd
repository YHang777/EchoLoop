extends SceneTree
## Mouse hover probe for the menu audit: moves the mouse over known on-screen rows of
## Settings and Play online at 1920x1080 and prints which row the menu thinks is hovered.
##   godot --path . --script res://tests/playtest/menu_hover_probe.gd -- --no-save
## Shots -> shots/ma_hover_*.png

var game


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)
	await _wait(8)


func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/ma_hover_%s.png" % n)


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await _wait(15)
	game.state = game.State.TITLE
	game._open_settings()
	var ui = GameSettings.inst().ui
	ui._set_tab(0)
	await _wait(10)
	# on-screen centres of rows in the 1080p shot: Resolution y=377, Anti-aliasing y=693
	for p in [Vector2(300, 377), Vector2(300, 693), Vector2(940, 503)]:
		await _move(p)
		print("settings hover at ", p, " -> sel ", ui.sel[0], " (", GameSettings.inst().rows_in(0)[ui.sel[0]]["id"], ")")
	await _snap("settings")
	ui.close()
	game.settings_open = false
	game._open_online()
	await _wait(20)
	var o = game.online_ui
	for p in [Vector2(960, 479), Vector2(960, 632), Vector2(960, 780)]:
		await _move(p)
		print("online hover at ", p, " -> sel ", o.sel)
	await _snap("online")
	o.visible = false
	game.settings_open = false
	quit()
