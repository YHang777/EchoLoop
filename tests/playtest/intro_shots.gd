extends SceneTree
## Renders the story intro at the midpoint of every shot (plus extra frames given as
## user args, in seconds) to tests/playtest/shots/intro_*.png. Needs a GPU (not headless).
## Run: godot --path . --script res://tests/playtest/intro_shots.gd [-- 12.5 40.2 ...]

const OUT := "res://tests/playtest/shots/"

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
	var extra := OS.get_cmdline_user_args()
	if extra.is_empty():
		for i in Cinematic.SHOTS.size():
			await _snap("%02d_%s" % [i, Cinematic.SHOTS[i]["id"]], cin.shot_mid(i))
	else:
		for a in extra:
			await _snap("t%05.1f" % float(a), float(a))
	quit(0)
