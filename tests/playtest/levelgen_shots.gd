extends "res://tests/shots.gd"
## Dealt jobs (scripts/levelgen.gd): the difficulty cards (title, hideout) and, for two jobs
## per difficulty, the briefing, the tablet overview and first-person views -> shots/lg_*.png.
## Run (needs a GPU, not headless):  godot --path . --script res://tests/playtest/levelgen_shots.gd -- --no-save [cards]


func _shots() -> void:
	get_root().size = Vector2i(1280, 720)
	await _wait(5)
	game.prog.persist = false
	game.menu_sel = 0
	game.hud.title_sel = 1
	await _snap("lg_title")
	game.prog.open_hideout(0)
	await _snap("lg_hideout_difficulty")
	game.prog.hideout.sel[0] = 4
	await _snap("lg_hideout_legend_locked")
	game.prog.close_hideout()
	if "cards" in OS.get_cmdline_user_args():
		quit()
		return
	for t in LevelGen.TIER_COUNT:
		for k in 2:
			var crew: int = [1, 2, 3, 4][(t + k * 2) % 4]
			var seed := LevelGen.deal(t, crew, 300 + 17 * k + 5 * t, false)
			game.set_players(crew)
			game.run_cmd("level", (LevelGen.JOB0 + t) | (seed << 8))
			var tag := "lg_%d_%s_%d" % [t, LevelGen.tier_info(t)["id"], k]
			print("%s: %s  (%s, crew %d, %dx%d)" % [tag, game.level.def["name"], game.level.def["theme"], crew,
				game.level.w, game.level.h])
			await _snap(tag + "_briefing")
			game.start_turn()
			game.freeze_ticks = 0
			for i in 30:
				game.sim_tick(_idle())
			game.tablet_up = true
			await _snap(tag + "_tablet")
			game.fog.apply_intel(Fog.I_BLUEPRINT | Fog.I_GUARDS | Fog.I_CAMS)   # the whole plan (as with bought intel)
			game.level.queue_redraw()
			await _snap(tag + "_tablet_blueprint")
			game.tablet_up = false
			_look(0.0, -0.08)
			await _snap(tag + "_fp")
			# deeper in: stand in the vault hall, facing the strongroom door
			var gen: Dictionary = game.level.def["gen"]
			var vd: Vector2i = gen["vault_door"]
			_place(game.lives[0], Level.center(vd - Vector2i(3, 0)))
			_look(0.0, -0.12)
			await _snap(tag + "_vault")
	quit()


func _idle() -> Array:
	var out: Array = []
	for i in game.lives.size():
		out.append(Actor.NEUTRAL)
	return out
