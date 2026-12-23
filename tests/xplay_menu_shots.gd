extends SceneTree
## Screenshots of Play online with the desktop's Room code (browser friends) row and page.
## Run:  godot --path . --resolution 1280x720 --script res://tests/xplay_menu_shots.gd -- --no-save
## Writes shots/xplay_menu.png and shots/xplay_browser.png.

var game


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_shots.call_deferred()


func _snap(name: String, frames := 30) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png("res://shots/xplay_%s.png" % name)


func _shots() -> void:
	await _snap("title_wait", 40)
	game._open_online()
	game.online_ui.sel = 3
	await _snap("menu")
	game.online_ui._go(game.online_ui.Page.BROWSER)
	await _snap("browser")
	quit()
