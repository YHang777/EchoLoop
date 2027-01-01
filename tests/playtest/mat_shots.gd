extends "res://tests/playtest/playtest.gd"
## The hideout's "Ready up" mat at the dark and the bright end of its pulse. Needs a GPU:
##   godot --path . --resolution 1600x900 --script res://tests/playtest/mat_shots.gd -- --no-save
## Writes shots/mat_<0..3>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	var hw = game.hideout_world
	hw.force = true
	hw.visited = true
	game.state = game.State.TITLE
	game.prog.open_hideout(-1)
	await _wait(40)
	hw.third_person = false
	hw.pos = Vector2(8.0, HideoutWorld.R.z - 1.2)
	hw.yaw = -0.5
	hw.pitch = -0.45
	for i in 4:
		await _wait(36)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/mat_%d.png" % i)
	quit()
