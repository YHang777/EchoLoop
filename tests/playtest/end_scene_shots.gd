extends "res://tests/playtest/playtest.gd"
## Frame sequences of the end-of-heist scenes (game._crew_beat, Heist3D._end_scene,
## Hud._draw_tally) plus the loot-grab arc. Needs a GPU; never
## writes the save:
##   godot --path . --resolution 1920x1080 --script res://tests/playtest/end_scene_shots.gd -- --no-save [tag=r9] [crew=1]
## Writes shots/art_end_<tag>_<win|fail>_<n>_<t>s.png, _grab_<n>.png.

var tag := "r9"
var crew := 3


func _shot(name: String) -> void:
	var t0 := Gfx.now()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/art_end_%s_%s.png" % [tag, name])
	print("shot ", name, " at %.2f" % game.beat_time())
	# saving a frame takes real time: hold the scene's clock still across it
	_hold(Gfx.now() - t0)


func _until(t: float) -> void:
	while game.beat_time() >= 0.0 and game.beat_time() < t:
		var t0 := Gfx.now()
		await process_frame
		_hold(Gfx.now() - t0 - 1.0 / 30.0)     # a stalled frame (a shader compiling) doesn't eat the scene


func _hold(lost: float) -> void:
	if lost <= 0.0:
		return
	game._beat_from += lost
	game._beat_until += lost
	game.fx_card_at += lost
	game.fx_spotted_at += lost
	var pu = game.prog.payout_ui if game.prog != null else null
	if pu != null and pu.get("_t0") != null:
		pu._t0 += lost


func _loot() -> Dictionary:
	for it in game.level.items:
		if it["kind"] == "loot":
			return it
	return {}


func _give(a: Actor) -> void:
	var it := _loot()
	if it.is_empty():
		return
	it["carrier"] = a
	a.held = it


func _crew_line() -> void:
	var a: Actor = game.lives[0]
	var d := Vector2(a.facing.x, a.facing.y).normalized()
	if d.length() < 0.5:
		d = Vector2.RIGHT
	var side := Vector2(-d.y, d.x)
	for i in range(1, game.lives.size()):
		var p: Vector2 = a.position + side * (float(i) - 0.0) * 30.0 * (1.0 if i % 2 == 0 else -1.0) * (1 + (i - 1) / 2)
		game.lives[i].position = p
		game.lives[i].prev_position = p
		game.lives[i].facing = a.facing


func _main() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
		elif a.begins_with("crew="):      # the win scene's crew (1 = solo)
			crew = int(a.substr(5))
	await _wait(5)
	game.prog.persist = false
	game.beat_forced = true
	game.third_person = true
	# ---- the loot grab: up over the head and into the bag, which pops on
	begin(0, 3)
	start()
	await _wait(40)
	var a: Actor = game.lives[0]
	var it := _loot()
	if not it.is_empty():
		a.position = it["pos"] + Vector2(-40, 0)
		a.prev_position = a.position
		a.facing = Vector2.RIGHT
		look(0.0, -0.25)
		await _wait(30)
		_give(a)
		for k in [4, 9, 16, 30]:
			await _wait(k - (0 if k == 4 else [4, 9, 16, 30][[4, 9, 16, 30].find(k) - 1]))
			await _shot("grab_%02d" % k)
	# ---- the win: 4 s, eight stills (after a skipped warm-up run, so nothing compiles mid-scene)
	_crew_line()
	await _wait(20)
	game._win()
	await _wait(60)
	game._skip_crew_beat()
	await _wait(30)
	if game.prog.payout_ui != null:
		game.prog.payout_ui.visible = false
	begin(0, crew)
	start()
	await _wait(40)
	_give(game.lives[0])
	_crew_line()
	await _wait(60)
	game._win()
	var i := 0
	for t in [0.3, 0.8, 1.35, 1.75, 2.2, 2.7, 3.3, 3.65]:
		await _until(t)
		await _shot("win_%d_%.2fs" % [i, t])
		i += 1
	await _until(9.0)
	await _wait(30)
	await _shot("win_card")
	# ---- caught: 0.55 + 3.2 s, eight stills
	if game.prog.payout_ui != null:
		game.prog.payout_ui.visible = false      # (the win's receipt: a real game closes it first)
	for lv in range(0, 10):          # the first training heist with a guard in it
		begin(lv, 3)
		if not game.level.guards.is_empty() and not _loot().is_empty():
			break
	start()
	await _wait(40)
	a = game.lives[0]
	_crew_line()
	_give(a)
	await _wait(30)
	if not game.level.guards.is_empty():      # the guard who caught them, a few metres off
		var g: Dictionary = game.level.guards[0]
		var f := Vector2(a.facing.x, a.facing.y).normalized()
		g["pos"] = a.position + f.rotated(0.5) * 44.0
		g["dir"] = -f.rotated(0.5)
		g["prev"] = g["pos"]
	game._fail({"actor": a, "by": "Guard"})
	i = 0
	for t in [0.15, 0.6, 0.9, 1.2, 1.55, 2.0, 2.6, 3.3]:
		await _until(t)
		await _shot("fail_%d_%.2fs" % [i, t])
		i += 1
		if is_equal_approx(t, 1.2):
			await _shot("fail_guard_bag")
			print("guards ", game.level.guards.size(), " level ", game.level_index)
	await _until(9.0)
	await _wait(30)
	await _shot("fail_card")
	quit()
