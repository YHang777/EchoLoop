extends "res://tests/playtest/playtest.gd"
## Echo art review (docs/ART_BIBLE.md "Echoes"): three loops walked on different routes, then
## the fourth with all three echoes replaying, so the tint ladder (loop 1 / 2 / 3), the rim
## and the trail show in play. Needs a GPU; never writes the save:
##   godot --path . --resolution 1920x1080 --script res://tests/playtest/echo_shots.gd -- --no-save [tag=a]
## Writes shots/art_echo_<tag>_<view>.png.

var tag := "a"


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/art_echo_%s_%s.png" % [tag, name])
	print("shot ", name)


## Tick the sim with the frames (so echoes walk and their trails form while we look).
func _tickview(plans: Array, sts: Array, frames: int) -> void:
	for i in frames:
		if game.is_playing():
			game.sim_tick(bot_inputs(plans, sts))
		await process_frame


func _main() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
	await _wait(5)
	game.prog.persist = false
	begin(0, 1)
	var routes := [[V(2, 9), V(9, 9), {"end": 1}], [V(2, 9), V(6, 7), V(11, 7), {"end": 1}],
		[V(2, 9), V(6, 11), V(11, 11), {"end": 1}]]
	for r in routes:
		var sts := start()
		run([r], sts)
		run([[]], sts, game.tick + 5)
		finish_loop()
		await _wait(5)
	var sts := start()
	game.third_person = true
	look(PI / 2.0, -0.2)       # the echoes walk south from the spawn
	var plans := [[{"wait": 30}]]
	await _tickview(plans, sts, 55)
	await _shot("tp_a")
	for g in game.ghosts:
		var c: Dictionary = game.heist._chars.get(g.get_instance_id(), {})
		print("ghost %s pos=%s vis=%s scale=%s fade=%s" % [g.tag, g.position, c["root"].visible if c else "-",
			c["model"].scale if c else "-", c.get("fade", "-")])
	print("me ", game.lives[0].position)
	await _tickview(plans, sts, 60)
	await _shot("tp_b")
	game.third_person = false
	look(PI / 2.0, -0.12)
	await _tickview(plans, sts, 20)
	await _shot("fp")
	quit()
