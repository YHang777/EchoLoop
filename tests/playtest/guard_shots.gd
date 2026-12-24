extends "res://tests/playtest/playtest.gd"
## Guard readability review (docs/ART_BIBLE.md "Guard spec"): the briefing overhead, then a
## first-person and a third-person look at the nearest guard from where the crew spawns.
## Needs a GPU; never writes the save:
##   godot --path . --resolution 1920x1080 --script res://tests/playtest/guard_shots.gd -- --no-save [tag=a] [level=N] [old]
## old: the guards' warm rim off (the "before"). Writes shots/art_guard_<tag>_<view>.png.

var tag := "a"


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/art_guard_%s_%s.png" % [tag, name])
	print("shot ", name)


func _rims(on: bool) -> void:
	for n: Dictionary in game.heist._guards:
		Cute.guard_rim(n["root"], on)


func _main() -> void:
	var lvl := 0
	var old := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
		elif a.begins_with("level="):
			lvl = int(a.substr(6))
		elif a == "old":
			old = true
	await _wait(5)
	game.prog.persist = false
	begin(lvl, 1)
	await _wait(40)
	_rims(not old)
	await _shot("overhead")
	var sts := start()
	await _wait(20)
	_rims(not old)
	var me: Vector2 = game.lives[0].position
	var best := Vector2.ZERO
	var bd := INF
	for g in game.level.guards:
		var d: float = (g["pos"] as Vector2).distance_to(me)
		if d < bd:
			bd = d
			best = g["pos"]
	print("nearest guard at %.1f m" % (bd / Level.TILE * 2.0))
	var to := best - me
	look(atan2(to.y, to.x), -0.06)
	for i in 30:
		if game.is_playing():
			game.sim_tick(bot_inputs([[{"wait": 30}]], sts))
		await process_frame
	await _shot("fp")
	game.third_person = true
	await _wait(20)
	await _shot("tp")
	quit()
