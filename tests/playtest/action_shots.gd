extends "res://tests/playtest/playtest.gd"
## The crew's body during emotes and held actions, from the third-person camera: the feet must
## stay under the body during and after every emote (a Faint once left both feet stuck out to
## one side, turned on edge), and a first-person player's emote or held action blends to the
## third-person camera and back. Needs a GPU; never writes the save:
##   godot --path . --resolution 1280x720 --script res://tests/playtest/action_shots.gd -- --no-save [tag=a] [out=DIR]
## Writes <out>/action_<tag>_<name>.png (default out: tests/playtest/shots).

var tag := "a"
var out_dir := OUT


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	root.get_texture().get_image().save_png(out_dir.path_join("action_%s_%s.png" % [tag, name]))
	var c: Dictionary = game.heist._chars.get(game.lives[0].get_instance_id(), {})
	var feet := ""
	if not c.is_empty():
		for f in c["feet"]:
			feet += " (%.2f %.2f %.2f rz %.2f)" % [f.position.x, f.position.y, f.position.z, f.rotation.z]
	print("shot %s  view=%s%s  feet%s  em=%s %.2f" % [name, "TP" if game.third_person else "FP",
		" (auto %.2f)" % game.local_view().auto_k if game.local_view().auto_k > 0.0 else "", feet,
		c.get("em", ""), Cute._rx(c, "em")])


## Ticks the sim `n` ticks at its real rate (the render-side animation runs on frame time),
## the first carrying `bits` (an emote...).
func _tick(n: int, bits := 0, hold := 0) -> void:
	var t0 := Time.get_ticks_usec()
	for i in n:
		while Time.get_ticks_usec() - t0 < int(i * 1e6 / 60.0):
			await process_frame
		var f := Actor.NEUTRAL
		if i == 0:
			f |= bits
		if hold != 0:
			f |= hold
		game.sim_tick([f])
		await process_frame


func _main() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
		elif a.begins_with("out="):
			out_dir = a.substr(4)
	await _wait(5)
	game.prog.persist = false
	begin(0, 1)
	start()
	game.third_person = true
	look(PI * 0.5, -0.45)
	await _tick(40)
	await _shot("stand")
	# every wheel emote in third person: mid-way, then a beat after it ends
	for k in Cute.WHEEL.size():
		var kind: String = Cute.WHEEL[k][0]
		var dur := float(Cute.EMOTES[kind])
		await _tick(int(dur * 60.0 * 0.55), Actor.emote_bits(k))
		await _shot("tp_%s_mid" % kind)
		await _tick(int(dur * 60.0 * 0.45) + 60)
		await _shot("tp_%s_after" % kind)
	# first person: the emote blends out to third person and back
	game.third_person = false
	look(PI * 0.5, -0.2)
	await _tick(40)
	await _shot("fp_before")
	await _tick(20, Actor.emote_bits(1))      # Twirl
	await _shot("fp_twirl_blend")
	await _tick(40)
	await _shot("fp_twirl_mid")
	await _tick(90)
	await _shot("fp_twirl_after")
	# first person, E held (a held action): out to third person after a moment, back on release
	await _tick(50, 0, Actor.USE_HELD)
	await _shot("fp_hold_mid")
	await _tick(80)
	await _shot("fp_hold_after")
	# a Faint seen from first person (the feet land back under the body after)
	await _tick(80, Actor.emote_bits(4))
	await _shot("fp_faint_mid")
	await _tick(140)
	game.third_person = true
	await _tick(30)
	await _shot("tp_after_all")
	quit()
