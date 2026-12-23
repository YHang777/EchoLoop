extends "res://tests/hideout_world_shots.gd"
## Art review of the hideout (docs/ART_BIBLE.md "Hideout"): four fixed views of the late-game
## Print Shop, nothing walked. Needs a GPU; never writes the save:
##   godot --path . --resolution 1920x1080 --script res://tests/playtest/hideout_art.gd -- --no-save [tag=<t>] [art=old]
## Writes shots/art_ho_<tag>_<view>.png.


func _shots() -> void:
	await _wait(5)
	var tag := "a"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
	var prog: Progression = game.prog
	prog.persist = false
	prog.reset_state()
	hw = game.hideout_world
	hw.force = true
	hw.visited = true
	game.state = game.State.TITLE
	prog.open_hideout(-1)
	await _wait(10)
	_late(prog)
	hw.room.refresh(prog, game)
	hw._me_key = ""
	_at(Vector2(9.4, 8.6), 0.35, -0.2)
	var views := [["overview", Vector3(8.0, 3.05, 10.6), Vector3(8.0, 0.7, 2.6)],
		["se", Vector3(15.4, 3.0, 10.4), Vector3(6.0, 0.6, 3.0)],
		["sw", Vector3(0.6, 3.0, 10.4), Vector3(10.0, 0.8, 2.0)],
		["beam", Vector3(8.0, 1.5, 9.0), Vector3(8.0, 2.7, 4.8)]]
	for v in views:
		hw.shot_cam = _look(v[1], v[2])
		await _wait(30)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/art_ho_%s_%s.png" % [tag, v[0]])
		print("shot ", v[0])
	quit()
