extends "res://tests/playtest/playtest.gd"
## Round 15: the eight heist paintings side by side, plain and museum framed, and the third-person
## camera with a wall 0.4 / 1 / 2 m behind you and in the open. Needs a GPU; never writes the save:
##   godot --path . --resolution 1600x900 --script res://tests/playtest/r15_shots.gd -- --no-save
## Writes shots/r15_*.png.


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/r15_%s.png" % name)


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.third_person = true
	begin(0, 1)
	start()
	await _wait(20)
	var a: Actor = game.lives[0]
	var lv = game.level
	# a floor cell with a wall behind (west) and six free cells in front
	var at := Vector2i(-1, -1)
	for y in lv.h:
		for x in range(1, lv.w - 7):
			if at.x < 0 and lv.tile_at(Vector2i(x - 1, y)) == Level.WALL and range(7).all(func(i): return lv.tile_at(Vector2i(x + i, y)) == Level.FLOOR):
				at = Vector2i(x, y)
	for gap in [0.4, 1.0, 2.0, 5.0]:
		a.position = Vector2(at.x * Level.TILE + 9.0 + (gap - 0.4) / Heist3D.S, (at.y + 0.5) * Level.TILE)
		a.prev_position = a.position
		a.facing = Vector2.RIGHT
		look(0.0, -0.1)
		await _wait(60)
		await _snap("tp_%.1f" % gap)
	var hw = game.hideout_world
	hw.force = true
	hw.visited = true
	game.state = game.State.TITLE
	game.prog.open_hideout(-1)
	await _wait(20)
	for k in 2:
		hw.pos = [Vector2(8.0, HideoutWorld.R.z - 0.5), Vector2(8.0, HideoutWorld.R.z - 3.0)][k]
		hw.yaw = 0.0
		hw.pitch = -0.1
		hw.third_person = true
		await _wait(60)
		await _snap("hide_%d" % k)
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 900)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	for i in 16:
		var pr: Dictionary = PropLib.get_prop("painting" if i < 8 else "museum_painting", i % 8)
		for part in ["main", "detail"]:
			var mi := MeshInstance3D.new()
			mi.mesh = pr[part]
			mi.position = Vector3((i % 8 - 3.5) * 2.05, 1.7 - 1.75 * (i / 8), 0)
			vp.add_child(mi)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.5, 0.3, 0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 40
	vp.add_child(cam)
	for h in 2:
		cam.position = Vector3(-4.1 + 8.2 * h, 2.5, 6.2)
		await _wait(10)
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://shots/r15_art_%d.png" % h)
	quit()
