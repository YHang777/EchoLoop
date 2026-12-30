extends "res://tests/shots.gd"
## The title's crew scene (scripts/title_scene.gd) on several maps, with the emotes playing.
## Run (needs a GPU): godot --path . --resolution 1280x720 --script res://tests/playtest/title_shots.gd -- --no-save [levels=0,1,2,3]
## Writes shots/title_<level>_<n>.png.


func _shots() -> void:
	var list: Array = [0, 1, 2, 3]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("levels="):
			list = Array(a.substr(7).split(",")).map(func(s): return int(s))
	await _wait(5)
	game.prog.persist = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	for i in list:
		game.level_seed = 401 + i
		game.load_level(i)
		game.state = game.State.TITLE
		for n in 2:
			await create_timer(2.6).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://shots/title_%d_%d.png" % [i, n])
		print("title ", i, " spot ", game.title_scene.spot)
	quit()
