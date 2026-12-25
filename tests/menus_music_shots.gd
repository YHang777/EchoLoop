extends "res://tests/run_tests.gd"
## Screenshots: the crew peeking in on the title (each edge) and the loading curtain's tips.
## Needs a GPU. The save is never written:
##   godot --path . --resolution 1920x1080 --script res://tests/menus_music_shots.gd -- --no-save [pc]
##   godot --path . --resolution 1688x780 --script res://tests/menus_music_shots.gd -- --no-save --touch --web-dpr=2 phone
## -> shots/mm_<tag>_*.png

var tag := "pc"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			tag = a
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_shots.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var img := root.get_texture().get_image()
	img.save_png("res://shots/mm_%s_%s.png" % [tag, name])
	print("shot mm_%s_%s %s" % [tag, name, img.get_size()])


func _shots() -> void:
	await _wait(10)
	if game.intro != null:
		game.intro.queue_free()
		game.intro = null
	if game.guide != null:
		game.guide.asking = false
	game.prog.persist = false
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	game.menu_sel = 0
	await _wait(30)
	await create_timer(2.0).timeout
	await _snap("0_title")
	var seats := {"right": "A", "top": "B", "bottom": "C"}
	for edge in ["right", "top", "bottom"]:
		if not game.peek.force(edge, seats[edge]):
			print("no free spot on the ", edge)
			continue
		await create_timer(1.45).timeout       # mid-wave
		await _snap("1_peek_" + edge)
		await create_timer(1.6).timeout
	# Reduce motion: a fade, no wave
	Ui.calm_motion = true
	game.peek.force()
	await create_timer(1.0).timeout
	await _snap("2_peek_calm")
	Ui.calm_motion = false
	await create_timer(2.0).timeout
	# the loading curtain: a deal's wait card (tips rotate), then the build cover
	game.curtain.wait("Casing the building")
	await create_timer(1.2).timeout
	await _snap("3_tip_wait")
	await create_timer(6.0).timeout
	await _snap("4_tip_wait_next")
	game.curtain.unwait()
	await create_timer(0.6).timeout
	game.curtain.cover()
	game.curtain._frames = 1000000      # (hold it up for the shot)
	await _wait(5)
	await _snap("5_tip_cover")
	game.curtain._frames = 0
	await create_timer(1.0).timeout
	quit(0)
