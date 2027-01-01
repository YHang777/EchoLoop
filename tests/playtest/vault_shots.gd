extends "res://tests/playtest/playtest.gd"
## The vault entry as a player meets it: one dealt job per kind of vault lock, seen from 5.5 m and
## 2 m in front of the closed door, plus the training heist. Needs a GPU; never writes the save:
##   godot --path . --resolution 1600x900 --script res://tests/playtest/vault_shots.gd -- --no-save [tag=a]
## Writes shots/vault_<tag>_<kind>_<far|near>.png.

const KINDS := ["plate_vault", "wheel_vault", "dualkey_vault", "cryptex_vault"]


func _main() -> void:
	var tag := "a"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
	var phone := OS.get_cmdline_user_args().has("phone")      # (the phone layout: --resolution 844x390)
	await _wait(5)
	if phone:
		Touch.on = true
		Ui.compact = true
		game._fit_ui() if game.has_method("_fit_ui") else root.set_content_scale_size(Vector2i(844, 390))
	game.prog.persist = false
	var todo := KINDS.duplicate()
	for sd in range(1, 400):
		if todo.is_empty():
			break
		for t in [1, 2]:
			var id: int = (LevelGen.JOB0 + t) | (sd << 8)
			var def: Dictionary = LevelGen.generate(t, sd, 2)
			var gen: Dictionary = def.get("gen", {})
			var kind := ""
			for d in gen.get("devices", []):
				if String(d.get("kind", "")) in todo:
					kind = String(d["kind"])
			if kind == "":
				continue
			todo.erase(kind)
			print(kind, " ", sd, " tier ", t)
			game.set_players(2)
			game.run_cmd("level", id)
			start()
			await _wait(10)
			var vd: Vector2i = game.level.def["gen"]["vault_door"]
			for far in [true, false]:
				var a: Actor = game.lives[0]
				a.position = Level.center(vd) - Vector2(5.5 if far else 2.2, 0.0) / Heist3D.S
				a.prev_position = a.position
				look(0.0, 0.0)
				game.fog.reveal(game.lives)
				await _wait(50)
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://shots/vault_%s_%s_%s.png" % [tag, kind, "far" if far else "near"])
			# from a spot beside the thing that opens it: the marker, the prompt
			var left: Array = VaultEntry.status(game.level)["next"]["left"]
			var b: Actor = game.lives[0]
			var c: Vector2i = left[0]
			for d in [Vector2i(0, 2), Vector2i(0, -2), Vector2i(-2, 0), Vector2i(2, 0)]:
				if game.level.tile_at(c + d) == Level.FLOOR and game.level.tile_at(c + d / 2) == Level.FLOOR:
					b.position = Level.center(c + d)
					b.prev_position = b.position
					look(Vector2(-d).angle(), -0.1)
			game.fog.reveal(game.lives)
			await _wait(50)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://shots/vault_%s_%s_dev.png" % [tag, kind])
	print("left ", todo)
	quit()
