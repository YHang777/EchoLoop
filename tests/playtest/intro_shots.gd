extends SceneTree
## Renders the story intro to tests/playtest/shots/intro_*.png. Needs a GPU (not headless).
##   (no args)          the midpoint of every shot
##   -- sweep           four moments per shot (15/40/65/90 %), to catch overlaps and motion
##   -- sweep crash knock   the sweep for the named shots only
##   -- 12.5 40.2 ...   extra frames at the given film times (seconds)
## Run: godot --path . --script res://tests/playtest/intro_shots.gd [-- args]

const OUT := "res://tests/playtest/shots/"
const SWEEP := [0.15, 0.4, 0.65, 0.9]

var cin: Cinematic


func _initialize() -> void:
	cin = Cinematic.new()
	cin.playing = false
	root.add_child(cin)
	_main.call_deferred()


func _snap(name: String, time: float) -> void:
	cin.seek(time)
	for i in 6:
		await process_frame
		cin.seek(time)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.get_texture().get_image().save_png(OUT + "intro_" + name + ".png")
	print("shot ", name, " @ ", time)


func _main() -> void:
	for i in 8:
		await process_frame
	var extra := Array(OS.get_cmdline_user_args()).filter(func(a): return not String(a).begins_with("--"))
	if extra.is_empty():
		for i in Cinematic.SHOTS.size():
			await _snap("%02d_%s" % [i, Cinematic.SHOTS[i]["id"]], cin.shot_mid(i))
	elif extra[0] == "sweep":
		var only := extra.slice(1)
		for i in Cinematic.SHOTS.size():
			var id: String = Cinematic.SHOTS[i]["id"]
			if not only.is_empty() and not id in only:
				continue
			var start := cin.shot_mid(i) - float(Cinematic.SHOTS[i]["dur"]) * 0.5
			for j in SWEEP.size():
				await _snap("sweep_%02d_%s_%d" % [i, id, j], start + float(Cinematic.SHOTS[i]["dur"]) * SWEEP[j])
	else:
		for a in extra:
			await _snap("t%05.1f" % float(a), float(a))
	quit(0)
