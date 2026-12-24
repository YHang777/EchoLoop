extends "res://tests/playtest/playtest.gd"
## Your own emote in first person (mitts only, never your body) and in third person, for all
## eight wheel emotes, plus the wheel open in first person. Emotes go in as input bits, the
## way the wheel sends them. Needs a GPU; never writes the save:
##   godot --path . --resolution 1920x1080 --script res://tests/playtest/emote_fp_shots.gd -- --no-save [tag=a] [view=fp|tp|both]
## Writes shots/art_emfp_<tag>_<view>_<emote>.png.

var tag := "a"
## How far into each emote to shoot (s): a moment where it reads.
const AT := {"party": 0.45, "twirl": 0.6, "flex": 0.8, "slide": 0.9, "faint": 1.3, "roll": 0.5, "sideeye": 0.9, "bonk": 0.45}


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/art_emfp_%s_%s.png" % [tag, name])
	print("shot ", name)


func _stand(frames: int, extra := 0) -> void:
	for i in frames:
		if game.is_playing():
			game.sim_tick([Actor.encode(0, 0, Actor.yaw_to_q(game.local_view().yaw), false, false, false) | (extra if i == 0 else 0)])
		await process_frame


func _main() -> void:
	var view := "both"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
		elif a.begins_with("view="):
			view = a.substr(5)
	await _wait(5)
	game.prog.persist = false
	begin(0, 1)
	start()
	look(0.0, -0.1)
	var views := ["fp", "tp"] if view == "both" else [view]
	for vw in views:
		game.third_person = vw == "tp"
		await _stand(20)
		if vw == "fp":
			game.emote_wheel = true
			game.ping_aim = Vector2(0, -80)
			await _wait(14)
			await _shot("fp_wheel")
			game.emote_wheel = false
			await _wait(14)
		for k in Cute.WHEEL.size():
			var kind: String = Cute.WHEEL[k][0]
			await _stand(roundi(float(AT[kind]) * 60.0), Actor.emote_bits(k))
			await _shot("%s_%s" % [vw, kind])
			await _stand(roundi((float(Cute.EMOTES[kind]) - float(AT[kind])) * 60.0) + 20)
	quit()
