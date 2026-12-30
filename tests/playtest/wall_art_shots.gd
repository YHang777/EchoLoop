extends "res://tests/hideout_world_shots.gd"
## Close-ups of the hideout's wall art (scripts/props/wall_art.gd) and the ready mat's words from
## two sides. Needs a GPU; never writes the save. Writes shots/wall_<view>.png:
##   godot --path . --resolution 1600x900 --script res://tests/playtest/wall_art_shots.gd -- --no-save


func _shots() -> void:
	await _wait(5)
	var prog: Progression = game.prog
	prog.persist = false
	prog.reset_state()
	hw = game.hideout_world
	hw.force = true
	hw.visited = true
	game.state = game.State.TITLE
	prog.open_hideout(-1)
	await _wait(60)
	_at(Vector2(9.4, 8.6), 0.35, -0.2)
	var mat := Vector3(LobbyReady.MAT.x, 0.0, LobbyReady.MAT.y)
	for v in [["gig", Vector3(1.5, 1.75, 9.5), Vector3(0.0, 1.7, 9.7)], ["echoes", Vector3(2.7, 1.8, 9.3), Vector3(2.7, 1.85, 11.0)],
			["map", Vector3(14.3, 1.8, 2.9), Vector3(16.0, 1.8, 2.7)], ["tools", Vector3(1.6, 1.6, 6.5), Vector3(0.0, 1.5, 6.3)],
			["mat_door", mat + Vector3(0, 1.6, 2.4), mat], ["mat_desk", mat + Vector3(-0.6, 1.6, -2.4), mat]]:
		hw.shot_cam = _look(v[1], v[2])
		await _wait(60)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/wall_%s.png" % v[0])
	quit()
