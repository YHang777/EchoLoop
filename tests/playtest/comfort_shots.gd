extends "res://tests/playtest/playtest.gd"
## Screenshots of Settings > Comfort in a heist: every colour-blind mode on the same two
## staged views (a laser gate with loot pinged; a guard's cone filling, pings, a noise ring,
## sound captions and the tap-to-toggle "Holding" pill). Needs a GPU; never writes the save:
##   godot --path . --resolution 1600x900 --script res://tests/playtest/comfort_shots.gd -- --no-save
## Writes tests/playtest/shots/comfort_<view>_<mode>.png.


func _put_at(a: Actor, p: Vector2, face: Vector2) -> void:
	a.position = p
	a.prev_position = p
	a.facing = face.normalized()


func _pin(player: String, pos: Vector2, ctx: int, kind := 0, ref := -1) -> void:
	game.heist.pings_fx.add_pin({"player": player, "tag": player, "color": Gfx.PLAYER[player], "pos": pos, "ctx": ctx,
		"kind": kind, "ref": ref, "ghost": false, "aimed": true, "tick": randi() % 100})


## A spot `d` px from p with a clear line to it: [spot, direction from the spot to p].
func _view_of(p: Vector2, d: float) -> Array:
	var best := [p + Vector2(d, 0), Vector2.LEFT]
	var best_l := -1.0
	for i in 16:
		var ang := TAU * i / 16.0
		var l: float = game.heist.sight_ray(p, ang, d + 80.0)
		if l > best_l:
			best_l = l
			best = [p + Vector2.from_angle(ang) * minf(d, l - 24.0), -Vector2.from_angle(ang)]
	return best


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	var gs := GameSettings.inst()
	gs.set_value("sound_captions", true, false)
	begin(1, 2)        # 2. Over the Gap: a laser gate, a patrolling guard
	start()
	await _wait(30)
	var h: Heist3D = game.heist
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	var lz: Vector2 = Level.center(game.level.lasers[0]["cell"]) if not game.level.lasers.is_empty() else a.position
	var gpos: Vector2 = game.level.guards[0]["pos"]
	for m in Palette.MODES.size():
		gs.set_value("colorblind", m, false)
		var tag: String = Palette.MODES[m].to_lower()
		# ---- the laser gate
		var lv := _view_of(lz, 130.0)
		_put_at(a, lv[0], lv[1])
		_put_at(b, lv[0] + (lv[1] as Vector2).orthogonal() * 50.0 + (lv[1] as Vector2) * 30.0, lv[1])
		look((lv[1] as Vector2).angle(), -0.1)
		h.pings_fx._new_loop()
		_pin("B", lz + (lv[1] as Vector2) * 40.0, CrewPings.CTX_HERE, Actor.PING_DANGER)
		game.hud._caps.clear()
		game.hud.sound_caption("laser")
		game.hud.sound_caption("door", lz)
		await snap("comfort_laser_%s" % tag)
		# ---- the guard: cone filling, pings, a noise ring, captions, the hold pill
		var gv := _view_of(gpos, 150.0)
		var dir: Vector2 = gv[1]
		var perp := dir.orthogonal()
		_put_at(a, gv[0], dir)
		_put_at(b, gv[0] + dir * 60.0 + perp * 40.0, -perp)
		game.level.guards[0]["dir"] = -dir
		game.level.guards[0]["sus"] = 0.6
		h.stealth_fx._fill_tick = -1
		game.level.tick += 1
		look(dir.angle(), -0.15)
		h.pings_fx._new_loop()
		_pin("A", gpos, CrewPings.CTX_GUARD, 0, 0)
		_pin("B", gv[0] + dir * 55.0 - perp * 45.0, CrewPings.CTX_HERE)
		_pin("A", gv[0] + dir * 100.0 + perp * 60.0, CrewPings.CTX_LOOT)
		_pin("B", gv[0] + dir * 90.0 - perp * 75.0, CrewPings.CTX_DOOR)
		h.stealth_fx.spawn_ring(gv[0] + dir * 50.0 + perp * 30.0, StealthFx.clatter_radius(game.level), Color(Gfx.NOISE, 0.6), 0.0)
		game.hud._caps.clear()
		game.hud.sound_caption("huh", gpos)
		game.hud.sound_caption("steps", gv[0] - dir * 100.0)
		game.hud.sound_caption("grab", null, "Picked up the painting")
		gs.use_toggle.latched = true
		await _wait(10)
		await snap("comfort_guard_%s" % tag)
		gs.use_toggle.latched = false
	gs.set_value("colorblind", 0, false)
	gs.set_value("sound_captions", false, false)
	quit()
