extends "res://tests/playtest/take_shots.gd"
## Guard players in the Rush on screen (docs/TAKE_IT_BACK.md). GPU. Writes shots/pvp_<name>.png.


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/pvp_%s.png" % name)


func _seat_as(seat: String) -> void:
	game.net.local_idx = Gfx.SEATS.find(seat)


func _run(n: int, keys := {}) -> void:
	for i in n:
		game.sim_tick(game.lives.map(func(a): return keys.get(a, Actor.NEUTRAL)))
		await process_frame


func _eye(a: Actor, at: Vector2, keys := 0) -> int:
	game.local_view().yaw = (at - a.position).angle()
	return Actor.encode(0, 0, Actor.yaw_to_q((at - a.position).angle()), false, false, false) | keys


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(2)
	game.run_cmd("level", Rush.JOB | (5 << 8))
	await _wait(60)
	await _snap("choose")
	game.run_cmd("level", Rush.JOB | ((5 | RushPvp.BIT) << 8))
	var cs: String = game.rush_cops()[0]
	var ts: String = game.players.filter(func(p): return p != cs)[0]
	_seat_as(ts)
	await _wait(60)
	await _snap("draft_thief")
	_seat_as(cs)
	game.rush_ui._shown = -1
	await _wait(60)
	await _snap("draft_guard")
	game.rush_pick = "sprinter"
	game.start_turn()
	game.freeze_ticks = 0
	var lv: Level = game.level
	for g in lv.guards:
		g["sleep_t"] = 99999
	var c: Actor = game.lives.filter(func(a): return a.cop)[0]
	var t: Actor = game.lives.filter(func(a): return not a.cop)[0]
	await _run(120)
	await _snap("headstart")
	c.ice = 0
	lv.tick = 500
	t.position = Level.center(Vector2i(16, 6))
	await _run(60, {t: Actor.encode(1, 0, 0, false, false, false)})
	c.position = Level.center(Vector2i(14, 7))
	c.prev_position = c.position
	var gem: Dictionary = lv.items.filter(func(i): return i["kind"] == "gem")[0]
	var was := t.position
	t.position = gem["pos"]
	await _run(3)
	t.position = was
	await _run(20, {c: _eye(c, t.position)})
	await _run(1, {c: _eye(c, t.position, Actor.THROW)})
	await _run(18, {c: _eye(c, t.position)})
	await _snap("guard_shot")
	_seat_as(ts)
	await _run(20, {t: _eye(t, c.position)})
	await _snap("frozen")
	await _run(70, {t: _eye(t, c.position)})
	c.position = t.position + (c.position - t.position).normalized() * 50.0
	await _run(8, {t: _eye(t, c.position), c: Actor.encode(0, 0, Actor.yaw_to_q((t.position - c.position).angle()), false, false, false)})
	await _snap("thief_sees")
	_seat_as(cs)
	await _run(1, {t: Actor.NEUTRAL | Actor.CRACK})
	c.position = Level.center(Vector2i(12, 6))
	await _run(25, {c: _eye(c, lv.rush_clues[-1]["pts"][1])})
	await _snap("guard_trail")
	c.nabbed = 2
	lv.rush_by[t.tag] = 2350
	lv.haul = 2350
	Rush.jail(lv, t)
	t.caught = 3
	await _run(2)
	await _wait(30)
	await _snap("end")
	quit()
