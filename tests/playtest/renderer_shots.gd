extends "res://tests/playtest/bench.gd"
## Same scenes under each renderer / quality, for side-by-side comparison.
## Run: godot --path . --resolution 1920x1080 --script res://tests/playtest/renderer_shots.gd -- --no-save [quality=low]
##      add --rendering-driver d3d12  or  --rendering-method gl_compatibility
## Writes tests/playtest/shots/rend_<renderer>_<quality>_*.png and prints fps per scene.

var pre := ""


func shot(name: String) -> void:
	await _wait(30)
	await measure(name, 1.0)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.get_texture().get_image().save_png(OUT + pre + name + ".png")


func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# quality=<0..3> needs the Settings autoload (settings.gd); otherwise the shipped look
	var q := "high"
	var st = root.get_node_or_null("Settings")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("quality=") and st != null:
			st.set_value("preset", int(a.substr(8)), false)
			q = "q" + a.substr(8)
	pre = "rend_%s_%s_" % [Gfx.current_renderer(), q]
	await _wait(20)
	say("== %s  %s" % [pre, RenderingServer.get_video_adapter_name()])
	_sim_loop()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for li in [0, 2]:
		game.set_players(2)
		game.load_level(li)
		record_loop(ref_plans(li, 2)["loops"][0], 20.0)
		await shot("h%d_briefing" % (li + 1))
		prerecord(wander_plans(rng, 2), 30.0)
		_drive = true
		await _wait(120)
		look(0.6, -0.1)
		game.third_person = false
		await shot("h%d_fp" % (li + 1))
		game.third_person = true
		await shot("h%d_tp" % (li + 1))
		if game.level.gear != null:
			game.level.gear.clouds.append({"pos": game.local_view().actor.position + Vector2(64, 0), "until": game.tick + 900})
		game.level.alarm = true
		look(0.0, -0.1)
		await shot("h%d_alarm_smoke" % (li + 1))
		_drive = false
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	game.prog.open_hideout(0)
	game.prog.hideout.tab = game.prog.hideout.T_WARDROBE
	await shot("hideout")
	var f := FileAccess.open("res://tests/playtest/%slog.txt" % pre, FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
