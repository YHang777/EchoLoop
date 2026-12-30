extends "res://tests/playtest/art_shots.gd"
## The guard cast in a real room under the game's own light (docs/ART_BIBLE.md "Guard spec"):
## every type built by Heist3D._make_guard, walking on the spot, seen by the crew's eye.
## Needs a GPU; never writes the save:
##   godot --path . --resolution 1280x720 --script res://tests/playtest/guard_cast_shots.gd -- --no-save [tag=a] [only=museum]
## Writes shots/art_cast_<tag>_<theme>_<a|b>.png.

const SETS := {"a": ["chief", "sleepy", "watcher"], "b": ["guard", "hound", "cat", "pup"]}


func _job(name: String, arg: int) -> void:
	game.set_players(4)
	game.run_cmd("level", arg)
	await _wait(5)
	game.start_turn()
	await _wait(30)
	var v := _vista(game.level)
	var d: Vector2i = v[1]
	var fwd := Vector3(d.x, 0, d.y)
	var side := Vector3(-d.y, 0, d.x)
	var from: Vector3 = game.heist.c3(v[0]) + fwd * 0.6
	for k: String in SETS:
		var figs: Array = []
		var kinds: Array = SETS[k]
		for i in kinds.size():
			var c: Dictionary = game.heist._make_guard(kinds[i])
			c["pace"] = 1.3
			c["root"].position = from + fwd * 3.6 + side * (i - (kinds.size() - 1) * 0.5) * 1.35
			c["root"].position.y = 0.0
			c["root"].rotation.y = _yaw(-d) + 0.25
			figs.append(c)
		_cam(from + Vector3(0, 1.05, 0), from + fwd * 3.6 + Vector3(0, 0.8, 0), 50.0)
		var t := 0.0
		for f in 40:
			t += 1.0 / 30.0
			for c: Dictionary in figs:
				if c.has("kind"):
					GuardModels.animate(c, {}, 1.0 / 30.0, t, 0.0, false, true)
				else:
					Cute.animate_guard(c, 1.0 / 30.0, t, false, 0.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/art_cast_%s_%s_%s.png" % [tag, name, k])
		for c: Dictionary in figs:
			c["root"].free()
	pin.on = false
