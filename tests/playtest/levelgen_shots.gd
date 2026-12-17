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
			var seed := _seed_with_devices(t, crew, 300 + 17 * k + 5 * t)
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
			# the co-op devices this job deals, each from where you'd work it
			var seen := {}
			for dv in gen["devices"]:
				var kind := String(dv["kind"])
				if seen.has(kind) or not SHOW.has(kind):
					continue
				seen[kind] = true
				var at: Vector2i = dv[SHOW[kind][0]] if not (dv[SHOW[kind][0]] is Array) else dv[SHOW[kind][0]][0]
				var from: Vector2i = dv[SHOW[kind][1]] if not (dv[SHOW[kind][1]] is Array) else dv[SHOW[kind][1]][0]
				await _view(from, at, tag + "_dev_" + kind)
			# a furnished room (the generator's per-style templates)
			# furnished rooms (the generator's per-style templates): two different kinds
			var props: Array = game.level.def.get("decor", [])
			var kinds := {}
			for e in props:
				var kind := String(e[2])
				if kind == "pillar" or kinds.has(kind) or kinds.size() >= 2:
					continue
				var pc := Vector2i(int(e[0]), int(e[1]))
				var spot := _floor_near(pc, 4)
				if spot.x >= 0:
					kinds[kind] = true
					await _view(spot, pc, tag + "_room_" + kind)
	quit()


## kind -> [cell to look at, cell to stand near]
const SHOW := {"mirror_relay": ["mirror", "stand"], "twin_scanner": ["cells", "fronts"], "keycard_reader": ["post", "behind"],
	"radio_lure": ["cell", "front"], "relay_door": ["cells", "fronts"], "breaker_laser": ["fuses", "fronts"]}


## A layout seed near `base` that deals one of the newer devices (Pro and up), so the shots show them.
func _seed_with_devices(t: int, crew: int, base: int) -> int:
	for i in 40:
		var sd := LevelGen.deal(t, crew, base + i * 13, false)
		if t == 0:
			return sd
		for dv in LevelGen.generate(t, sd, crew)["gen"]["devices"]:
			if String(dv["kind"]) in ["mirror_relay", "twin_scanner", "keycard_reader", "radio_lure"]:
				return sd
	return LevelGen.deal(t, crew, base, false)


func _floor_near(c: Vector2i, d: int) -> Vector2i:
	for r in range(d, 0, -1):
		for o in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r), Vector2i(r, r), Vector2i(-r, -r), Vector2i(r, -r), Vector2i(-r, r)]:
			var n: Vector2i = c + o
			if game.level.tile_at(n) == Level.FLOOR and not game.level._solid.has(n):
				return n
	return Vector2i(-1, -1)


## Stand a step back from `from`, looking at `at`.
func _view(from: Vector2i, at: Vector2i, name: String) -> void:
	var back := Vector2(from - at).normalized()
	var stand := from
	for k in [2, 1]:
		var c := from + Vector2i(roundi(back.x * k), roundi(back.y * k))
		if game.level.tile_at(c) == Level.FLOOR and not game.level._solid.has(c):
			stand = c
			break
	_place(game.lives[0], Level.center(stand))
	_look((Level.center(at) - Level.center(stand)).angle(), -0.15)
	await _snap(name)


func _idle() -> Array:
	var out: Array = []
	for i in game.lives.size():
		out.append(Actor.NEUTRAL)
	return out
