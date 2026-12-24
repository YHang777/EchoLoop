extends "res://tests/playtest/playtest.gd"
## Screenshots of the co-op / echo / stealth readability layer (scripts/ping.gd,
## scripts/echo_marks.gd, scripts/stealth_fx.gd). Needs a GPU; never writes the save:
##   godot --path . --resolution 1600x900 --script res://tests/playtest/coop_fx_shots.gd -- --no-save
## Writes tests/playtest/shots/coop_*.png. The scenes are staged (pins, rings, marks and notes
## placed by hand on a paused sim) so each one shows clearly.


func _fwd(yaw: float) -> Vector2:
	return Vector2.from_angle(yaw)


func _put_at(a: Actor, p: Vector2, face: Vector2) -> void:
	a.position = p
	a.prev_position = p
	a.facing = face.normalized()


## A spot `d` px from guard 0 with a clear view of him: [spot, direction from the spot to him].
func _guard_view(d: float) -> Array:
	var g: Vector2 = game.level.guards[0]["pos"]
	var best := [g + Vector2(d, 0), Vector2.LEFT]
	var best_l := -1.0
	for i in 16:
		var ang := TAU * i / 16.0
		var l: float = game.heist.sight_ray(g, ang, d + 80.0)
		if l > best_l:
			best_l = l
			best = [g + Vector2.from_angle(ang) * minf(d, l - 24.0), -Vector2.from_angle(ang)]
	return best


func _pin(player: String, pos: Vector2, ctx: int, kind := 0, ref := -1) -> void:
	game.heist.pings_fx.add_pin({"player": player, "tag": player, "color": Gfx.PLAYER[player], "pos": pos, "ctx": ctx,
		"kind": kind, "ref": ref, "ghost": false, "aimed": true, "tick": randi() % 100})


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.third_person = true
	begin(2, 2)
	start()
	await _wait(30)
	var h: Heist3D = game.heist
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	var gv := _guard_view(150.0)
	var spot: Vector2 = gv[0]
	var dir: Vector2 = gv[1]
	var gpos: Vector2 = game.level.guards[0]["pos"]
	var perp := dir.orthogonal()
	# ---- pings of each kind, an off-screen one, a crewmate's name tag
	_put_at(a, spot, dir)
	_put_at(b, spot + dir * 70.0 + perp * 40.0, -perp)
	look(dir.angle(), -0.12)
	await _wait(20)
	_pin("A", gpos, CrewPings.CTX_GUARD, 0, 0)
	_pin("B", spot + dir * 55.0 - perp * 45.0, CrewPings.CTX_HERE)
	_pin("A", spot + dir * 110.0 + perp * 60.0, CrewPings.CTX_LOOT)
	_pin("B", spot + dir * 95.0 - perp * 75.0, CrewPings.CTX_DOOR)
	_pin("B", spot - dir * 120.0, CrewPings.CTX_HERE, Actor.PING_DANGER)     # behind you: the edge arrow
	game.fx_turn_start = -10.0      # (the GO banner has gone)
	await _wait(25)
	await snap("coop_pings_tags")
	h.pings_fx._new_loop()
	# ---- noise rings and a cone filling with suspicion
	var sf: StealthFx = h.stealth_fx
	a.sprinting = true
	sf.spawn_ring(a.position, StealthFx.sprint_radius(game.level, a), Color(a.color.lerp(Color.WHITE, 0.45), 0.6),
		Level.SPRINT_WALL / Level.SPRINT_NOISE)
	a.sprinting = false
	sf.spawn_ring(spot + dir * 60.0 + perp * 30.0, StealthFx.clatter_radius(game.level), Color(Gfx.GOLD, 0.6), 0.0)
	await _wait(18)
	await snap_now("coop_noise_rings")
	game.level.guards[0]["dir"] = -dir      # he looks down the hall towards us
	game.level.guards[0]["prev"] = gpos
	var side := perp * 60.0
	if game.level.blocks_box(gpos + side - dir * 20.0):
		side = -side
	_put_at(a, gpos + side - dir * 20.0, -dir)
	_put_at(b, spot - dir * 200.0, dir)
	look((-dir).angle(), -0.5)
	await _wait(10)
	for k in [0.35, 0.8]:
		game.level.guards[0]["sus"] = k
		sf._fill_tick = -1
		game.level.tick += 1
		await _wait(10)
		await snap_now("coop_cone_fill_%d" % int(k * 100))
	game.level.guards[0]["sus"] = 0.0
	game.level.tick += 1
	_put_at(a, spot, dir)
	# ---- footstep dust (desktop): B walking on the spot in front of the camera
	_put_at(b, spot + dir * 55.0 - perp * 18.0, perp)
	b.walking = true
	look(dir.angle(), -0.35)
	for f in 45:      # B steps sideways in front of the camera (the walk cycle drives the footfalls)
		b.prev_position = b.position
		b.position += perp * 0.8
		await process_frame
	say("dust puffs: %d" % h._puff.size())
	await snap_now("coop_footstep_dust")
	b.walking = false
	# ---- echoes: two recorded loops, then loop 3 with four echoes walking out
	start()      # (a clean loop 1: the staging above teleported the crew)
	await _wait(5)
	for loop in 2:
		_ticks(70, func(_t): return [Actor.encode(1, loop - 1 if loop == 0 else 1, 0, false, false, false), Actor.encode(1, -1 if loop == 1 else 0, 0, false, false, false)])
		game.sim_tick([Actor.NEUTRAL | Actor.END, Actor.NEUTRAL | Actor.END])
		var k := 0
		while game.is_playing() and k < 300:
			game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
			k += 1
		await _wait(5)
		finish_loop()
		start()
		await _wait(5)
	say("echoes: %d" % game.ghosts.size())
	h.echo_fx.refresh_recordings()
	# the first echo will grab in a moment; the second has been knocked off its path
	for r in game.recordings:
		var path: PackedVector2Array = r["path"]
		var at := mini(55, path.size() - 1)
		r["marks"] = [{"tick": at, "pos": path[at], "text": "grab" if r["loop"] == 1 else "button"}]
	_ticks(20, func(_t): return [Actor.NEUTRAL, Actor.NEUTRAL])
	var live: Actor = game.lives[0]
	for back in [110.0, 80.0, 50.0, 20.0, 0.0]:      # step back from the echoes (not into a wall)
		if not game.level.blocks_box(live.position - Vector2(back, 0)):
			_put_at(live, live.position - Vector2(back, 0), Vector2.RIGHT)
			break
	_put_at(game.lives[1], live.position + Vector2(0, 40), Vector2.RIGHT)
	look(0.0, -0.05)
	game.fx_turn_start = -10.0
	await _wait(25)
	await snap_now("coop_echo_badges_warning")
	# ---- the busy case: three pings, the echoes' warnings and a crewmate's name tag at once
	var gs: Array = game.ghosts
	_pin("A", gs[0].position + Vector2(18, -14), CrewPings.CTX_HERE)
	_pin("B", gs[mini(1, gs.size() - 1)].position + Vector2(10, 16), CrewPings.CTX_DOOR)
	_pin("B", live.position + Vector2(95, 24), CrewPings.CTX_LOOT)
	_put_at(game.lives[1], gs[mini(1, gs.size() - 1)].position + Vector2(-10, -34), Vector2.RIGHT)
	await _wait(12)
	await snap_now("coop_busy")
	h.pings_fx._new_loop()
	_put_at(game.lives[1], live.position + Vector2(0, 40), Vector2.RIGHT)
	for g in game.ghosts:
		if g.tag == "B2" or g.tag == "A2":
			g.position += Vector2(0, 26)
			g.prev_position = g.position
			break
	await _wait(12)
	await snap_now("coop_paradox_wobble")
	# ---- echo notes
	var ef: EchoMarks = h.echo_fx
	ef.add_note("A", live.position + Vector2(70, -20), 0, 1, game.tick, true)       # its moment: bouncing
	ef.add_note("A", live.position + Vector2(120, 30), 2, 2, game.tick + 600, true)
	ef.add_note("B", live.position + Vector2(160, -40), 3, 1, 900, false)
	await _wait(20)
	await snap_now("coop_echo_notes")
	game.note_wheel = true
	game.ping_aim = Vector2(60, 0)
	await _wait(6)
	await snap_now("coop_note_wheel")
	game.note_wheel = false
	quit()


func snap_now(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)
