extends "res://tests/playtest/playtest.gd"
## Round 16's other spots: the deep gap of training heist 2, the carried bag with its throw arc by a
## wall, a key door next to the vault, a dark relay switch. Needs a GPU:
##   godot --path . --resolution 1600x900 --script res://tests/playtest/r16_shots.gd -- --no-save
## Writes shots/r16_<name>.png.


func _snap(name: String, at: Vector2, yaw: float, pitch := -0.1) -> void:
	var a: Actor = game.lives[0]
	a.position = at
	a.prev_position = at
	look(yaw, pitch)
	game.fog.reveal(game.lives)
	await _wait(50)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/r16_%s.png" % name)


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(1)
	game.load_level(1)
	start()
	await _wait(10)
	var lv: Level = game.level
	var edge := Vector2i(-1, -1)
	for x in range(8, 20):
		for y in lv.h - 1:
			if edge.x < 0 and lv.tile_at(Vector2i(x, y)) == Level.FLOOR and lv.tile_at(Vector2i(x, y + 1)) == Level.CHASM:
				edge = Vector2i(x, y)
	await _snap("gap_far", Level.center(edge) + Vector2(0, -70), PI / 2 + 0.3, -0.15)
	await _snap("gap_edge", Level.center(edge) + Vector2(0, 6), PI / 2, -0.35)
	game.load_level(0)
	start()
	await _wait(10)
	lv = game.level
	for it in lv.items:
		if it["kind"] == "loot":
			it["locked"] = false
			it["carrier"] = game.lives[0]
			game.lives[0].held = it
	await _snap("bag_wall", Level.center(Vector2i(10, 1)), -PI / 2, 0.0)
	await _snap("bag_exit", Level.center(Vector2i(12, 9)), 0.0)
	for sd in range(1, 60):
		game.run_cmd("level", LevelGen.JOB0 | (sd << 8))
		start()
		await _wait(4)
		lv = game.level
		if lv.dev.relays.is_empty():
			continue
		var c: Vector2i = lv.dev.relays[0]["cell"]
		var d: Vector2i = lv.mounted[c][0]
		await _snap("relay", Level.center(c) + Vector2(d) * 110.0, Vector2(-d).angle(), 0.0)
		await _snap("relay_near", Level.center(c) + Vector2(d) * 52.0, Vector2(-d).angle(), 0.0)
		# its door, with an echo about to press that switch
		var ch: int = lv.dev.relays[0]["ch"]
		for dr in lv.doors:
			if ch in dr["chs"]:
				game.recordings = [{"player": "A", "loop": 1, "frames": PackedInt32Array(), "path": PackedVector2Array(),
					"marks": [{"tick": lv.tick + 900, "pos": Level.center(c), "text": "relay"}]}]
				await _snap("relay_door", Level.center(dr["cell"]) - Vector2(56, 0), 0.0, 0.0)
				game.recordings = []
				await _snap("wing_back", Level.center(dr["cell"]) + Vector2(150, 0), PI, 0.1)
		break
	quit()
